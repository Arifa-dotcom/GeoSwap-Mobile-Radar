from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, WebSocket, WebSocketDisconnect
from collections import defaultdict
from sqlalchemy import func, select
from sqlalchemy.orm import Session

import models
from database import SessionLocal, get_db
from schemas import WatchlistCreate
from security import decode_access_token, require_verified

router = APIRouter(prefix="/watchlists", tags=["watchlists"])
alert_connections: dict[int, set[WebSocket]] = defaultdict(set)


@router.post("")
def create_watchlist(
    payload: WatchlistCreate,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    if payload.keyword is None and payload.category is None:
        raise HTTPException(status_code=422, detail="A keyword or category is required")
    watchlist = models.Watchlist(
        user_id=user.user_id,
        keyword=payload.keyword,
        category=payload.category,
        radius_meters=min(payload.radius_meters, 10000),
        active=True,
    )
    db.add(watchlist)
    db.commit()
    db.refresh(watchlist)
    return {
        "watchlist_id": watchlist.watchlist_id,
        "keyword": watchlist.keyword,
        "category": watchlist.category,
        "radius_meters": watchlist.radius_meters,
    }


@router.get("")
def list_watchlists(
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    rows = db.scalars(
        select(models.Watchlist)
        .where(models.Watchlist.user_id == user.user_id)
        .order_by(models.Watchlist.created_at.desc())
    ).all()
    return {
        "watchlists": [
            {
                "watchlist_id": row.watchlist_id,
                "keyword": row.keyword,
                "category": row.category,
                "radius_meters": row.radius_meters,
                "active": row.active,
            }
            for row in rows
        ]
    }


async def scan_listing_watchlists(listing_id: int, db: Session):
    listing = db.get(models.Listing, listing_id)
    if listing is None:
        raise HTTPException(status_code=404, detail="Listing not found")
    stale_before = datetime.now(timezone.utc) - timedelta(minutes=30)
    nearby = db.execute(
        select(
            models.Watchlist,
            models.User,
            func.ST_Distance(models.User.geo_location, listing.geo_location),
        )
        .join(models.User, models.User.user_id == models.Watchlist.user_id)
        .where(
            models.Watchlist.active.is_(True),
            models.User.profile_status == "Verified",
            models.User.geo_location.is_not(None),
            models.User.location_updated_at >= stale_before,
            func.ST_DWithin(
                models.User.geo_location,
                listing.geo_location,
                func.least(models.Watchlist.radius_meters, 10000),
            ),
        )
    ).all()
    matches = []
    sent_count_by_user: dict[int, int] = {}
    deliveries = []

    for watchlist, user, distance in nearby:
        keyword_match = not watchlist.keyword or watchlist.keyword.lower() in (
            f"{listing.title} {listing.description} {listing.category}".lower()
        )
        category_match = not watchlist.category or watchlist.category.lower() == listing.category.lower()
        if not (keyword_match and category_match):
            continue

        hour_start = datetime.now(timezone.utc) - timedelta(hours=1)
        if user.user_id not in sent_count_by_user:
            sent_count_by_user[user.user_id] = db.scalar(
                select(func.count(models.MatchHistory.match_id)).where(
                    models.MatchHistory.user_id == user.user_id,
                    models.MatchHistory.notification_sent.is_(True),
                    models.MatchHistory.notification_sent_at >= hour_start,
                )
            ) or 0
        user_connections = list(alert_connections.get(user.user_id, set()))
        if user_connections and sent_count_by_user[user.user_id] >= 5:
            continue
        if user_connections:
            sent_count_by_user[user.user_id] += 1

        match = models.MatchHistory(
            user_id=user.user_id,
            listing_id=listing.item_id,
            watchlist_id=watchlist.watchlist_id,
            distance_meters=float(distance),
            notification_sent=bool(user_connections),
            notification_sent_at=datetime.now(timezone.utc) if user_connections else None,
        )
        db.add(match)
        matches.append({"user_id": user.user_id, "listing_id": listing.item_id, "distance_meters": float(distance)})
        for connection in user_connections:
            deliveries.append((connection, match, {
                "type": "watchlist_match",
                "item_id": listing.item_id,
                "title": listing.title,
                "distance_meters": float(distance),
            }))

    db.commit()
    delivery_failed = False
    for connection, match, payload in deliveries:
        try:
            await connection.send_json(payload)
        except (RuntimeError, WebSocketDisconnect):
            match.notification_sent = False
            match.notification_sent_at = None
            delivery_failed = True
    if delivery_failed:
        db.commit()
    return {"matches": matches}


@router.post("/scan")
async def scan_watchlists(
    listing_id: int,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    listing = db.get(models.Listing, listing_id)
    if listing is None:
        raise HTTPException(status_code=404, detail="Listing not found")
    if listing.owner_id != user.user_id:
        raise HTTPException(status_code=403, detail="Can only scan alerts for your own listing")
    return await scan_listing_watchlists(listing_id, db)


@router.websocket("/ws")
async def watchlist_websocket(websocket: WebSocket):
    token = websocket.query_params.get("token")
    if not token:
        await websocket.close(code=1008)
        return
    try:
        payload = decode_access_token(token)
        user_id = int(payload["sub"])
    except Exception:
        await websocket.close(code=1008)
        return
    db = SessionLocal()
    try:
        user = db.get(models.User, user_id)
        if user is None or user.profile_status != "Verified":
            await websocket.close(code=1008)
            return
    finally:
        db.close()
    await websocket.accept()
    alert_connections[user_id].add(websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        alert_connections[user_id].discard(websocket)
