import os
import hashlib
import hmac
import math
import uuid
from collections import defaultdict
from datetime import datetime, timedelta, timezone

from fastapi import Depends, FastAPI, File, HTTPException, Query, UploadFile, WebSocket, WebSocketDisconnect, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from fastapi.staticfiles import StaticFiles
from geoalchemy2 import Geometry
from geoalchemy2.shape import from_shape
from sqlalchemy import func, select
from sqlalchemy.orm import Session
from shapely.geometry import Point

from database import get_db
import models
from schemas import (
    ListingCreate,
    ListingUpdate,
    ListingReportCreate,
    LoginRequest,
    ModerationAction,
    RegisterRequest,
    ReportResolution,
    TokenResponse,
)
from security import (
    aes_encrypt,
    create_access_token,
    decode_access_token,
    hash_password,
    validate_jpg_png,
    validate_password,
    validate_phone,
    verify_password,
)
from config import settings

app = FastAPI(title="GeoSwap API", version="1.0.0")
MEDIA_DIRECTORY = os.getenv("MEDIA_DIRECTORY", os.path.join(os.path.dirname(__file__), "uploads"))
os.makedirs(MEDIA_DIRECTORY, exist_ok=True)
app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("CORS_ORIGINS", "*").split(","),
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

security = HTTPBearer(auto_error=False)


def current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(security),
    db: Session = Depends(get_db),
) -> models.User:
    if credentials is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Please sign in first to continue.",
        )
    try:
        payload = decode_access_token(credentials.credentials)
        user_id = int(payload["sub"])
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid or expired token") from exc
    user = db.get(models.User, user_id)
    if user is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Unknown user")
    return user


def require_verified(user: models.User = Depends(current_user)) -> models.User:
    if user.profile_status != "Verified":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Verified account required")
    return user


def require_moderator(user: models.User = Depends(current_user)) -> models.User:
    if user.account_role not in ("DEO", "Admin"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Moderator access required")
    return user


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/auth/register", response_model=TokenResponse)
def register(payload: RegisterRequest, db: Session = Depends(get_db)):
    if not validate_phone(payload.phone_number):
        raise HTTPException(status_code=422, detail="Phone number must be exactly 11 digits")
    if not validate_password(payload.password):
        raise HTTPException(status_code=422, detail="Password must contain 8 characters and at least 1 digit")
    if not validate_jpg_png(payload.display_picture):
        raise HTTPException(status_code=422, detail="Display picture must be JPG or PNG")
    if db.scalar(select(models.User).where(models.User.phone_number == payload.phone_number)):
        raise HTTPException(status_code=409, detail="Number already registered")

    user = models.User(
        full_name=payload.full_name.strip(),
        phone_number=payload.phone_number,
        password_hash=hash_password(payload.password),
        home_address=aes_encrypt(payload.address.strip()),
        profile_picture_path=payload.display_picture,
        profile_status="Pending",
        account_role="User",
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    token = create_access_token(user.user_id, user.account_role)
    return TokenResponse(access_token=token, profile_status=user.profile_status)


@app.post("/auth/login", response_model=TokenResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)):
    user = db.scalar(select(models.User).where(models.User.phone_number == payload.phone_number))
    if user is None or not verify_password(payload.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Invalid phone number or password")
    if user.profile_status == "Suspended":
        raise HTTPException(status_code=403, detail="Account suspended")
    token = create_access_token(user.user_id, user.account_role)
    return TokenResponse(access_token=token, profile_status=user.profile_status)


@app.get("/auth/me")
def me(user: models.User = Depends(current_user)):
    return {
        "user_id": user.user_id,
        "full_name": user.full_name,
        "phone_number": user.phone_number,
        "profile_status": user.profile_status,
        "account_role": user.account_role,
    }


@app.post("/media/upload")
async def upload_media(file: UploadFile = File(...)):
    extension = os.path.splitext(file.filename or "")[1].lower()
    allowed_extensions = {".jpg", ".jpeg", ".png"}
    valid_jpeg_types = {"image/jpeg", "image/jpg", "image/pjpeg"}
    valid_png_types = {"image/png"}
    content_type = (file.content_type or "").split(";")[0].strip().lower()

    if extension not in allowed_extensions:
        raise HTTPException(status_code=415, detail="Only JPG and PNG images are accepted")
    if content_type and content_type != "application/octet-stream":
        if extension in {".jpg", ".jpeg"} and content_type not in valid_jpeg_types:
            raise HTTPException(status_code=415, detail="Only JPG and PNG images are accepted")
        if extension == ".png" and content_type not in valid_png_types:
            raise HTTPException(status_code=415, detail="Only JPG and PNG images are accepted")
    content = await file.read(5 * 1024 * 1024 + 1)
    if len(content) > 5 * 1024 * 1024:
        raise HTTPException(status_code=413, detail="Image must be 5 MB or smaller")
    if extension in (".jpg", ".jpeg") and not content.startswith(b"\xff\xd8\xff"):
        raise HTTPException(status_code=415, detail="Invalid JPEG image")
    if extension == ".png" and not content.startswith(b"\x89PNG\r\n\x1a\n"):
        raise HTTPException(status_code=415, detail="Invalid PNG image")
    stored_name = f"{uuid.uuid4().hex}{extension}"
    with open(os.path.join(MEDIA_DIRECTORY, stored_name), "wb") as target:
        target.write(content)
    return {"path": f"/uploads/{stored_name}"}


app.mount("/uploads", StaticFiles(directory=MEDIA_DIRECTORY), name="uploads")


@app.post("/admin/users/{user_id}/moderate")
def moderate_user(
    user_id: int,
    payload: ModerationAction,
    actor: models.User = Depends(require_moderator),
    db: Session = Depends(get_db),
):
    user = db.get(models.User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")

    status_map = {
        "Approve": "Verified",
        "Reject": "Suspended",
        "Suspend": "Suspended",
        "Request Re-upload": "Pending",
    }
    user.profile_status = status_map[payload.action]
    if payload.target_item_id is not None:
        listing = db.get(models.Listing, payload.target_item_id)
        if listing is not None:
            listing.listing_status = "Available" if payload.action == "Approve" else "Reserved"

    db.add(models.AdminLog(
        actor_id=actor.user_id,
        target_user_id=user_id,
        target_item_id=payload.target_item_id,
        action_taken=payload.action,
        reason=payload.reason,
    ))
    db.commit()
    return {"user_id": user_id, "profile_status": user.profile_status}


@app.delete("/admin/listings/{item_id}")
def delete_listing_for_moderation(
    item_id: int,
    payload: ModerationAction,
    actor: models.User = Depends(require_moderator),
    db: Session = Depends(get_db),
):
    listing = db.get(models.Listing, item_id)
    if listing is None:
        raise HTTPException(status_code=404, detail="Listing not found")
    listing.listing_status = "Removed"
    db.add(models.AdminLog(
        actor_id=actor.user_id,
        target_user_id=listing.owner_id,
        target_item_id=item_id,
        action_taken="Delete Listing",
        reason=payload.reason,
    ))
    db.commit()
    return {"removed": True, "item_id": item_id}


@app.get("/admin/queue/users")
def pending_user_queue(
    actor: models.User = Depends(require_moderator),
    db: Session = Depends(get_db),
):
    users = db.scalars(
        select(models.User)
        .where(models.User.profile_status == "Pending")
        .order_by(models.User.created_at.asc())
    ).all()
    return {
        "users": [
            {
                "user_id": user.user_id,
                "full_name": user.full_name,
                "phone_number": user.phone_number,
                "profile_picture_path": user.profile_picture_path,
                "created_at": user.created_at,
            }
            for user in users
        ]
    }


@app.get("/admin/queue/listings")
def listing_moderation_queue(
    actor: models.User = Depends(require_moderator),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        select(models.Listing, models.User.full_name, models.User.phone_number)
        .join(models.User, models.User.user_id == models.Listing.owner_id)
        .where(models.Listing.listing_status.not_in(("Swapped", "Removed")))
        .order_by(models.Listing.created_at.desc())
    ).all()
    return {
        "listings": [
            {
                "item_id": listing.item_id,
                "title": listing.title,
                "description": listing.description,
                "category": listing.category,
                "item_condition": listing.item_condition,
                "listing_status": listing.listing_status,
                "image_paths": [listing.image_path_1, listing.image_path_2],
                "owner_id": listing.owner_id,
                "owner_name": owner_name,
                "owner_phone": owner_phone,
                "created_at": listing.created_at,
            }
            for listing, owner_name, owner_phone in rows
        ]
    }


@app.post("/listings/{item_id}/reports", status_code=201)
def report_listing(
    item_id: int,
    payload: ListingReportCreate,
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    listing = db.get(models.Listing, item_id)
    if listing is None:
        raise HTTPException(status_code=404, detail="Listing not found")
    if listing.owner_id == user.user_id:
        raise HTTPException(status_code=400, detail="You cannot report your own listing")
    report = models.ListingReport(
        listing_id=item_id,
        reporter_id=user.user_id,
        reason=payload.reason.strip(),
        status="Open",
    )
    db.add(report)
    db.commit()
    db.refresh(report)
    return {"report_id": report.report_id, "status": report.status}


@app.get("/admin/queue/reports")
def listing_reports_queue(
    actor: models.User = Depends(require_moderator),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        select(models.ListingReport, models.Listing, models.User.full_name)
        .join(models.Listing, models.Listing.item_id == models.ListingReport.listing_id)
        .join(models.User, models.User.user_id == models.ListingReport.reporter_id)
        .where(models.ListingReport.status == "Open")
        .order_by(models.ListingReport.created_at.asc())
    ).all()
    return {
        "reports": [
            {
                "report_id": report.report_id,
                "item_id": listing.item_id,
                "listing_title": listing.title,
                "listing_description": listing.description,
                "image_paths": [listing.image_path_1, listing.image_path_2],
                "reporter_name": reporter_name,
                "reason": report.reason,
                "created_at": report.created_at,
            }
            for report, listing, reporter_name in rows
        ]
    }


@app.post("/admin/queue/reports/{report_id}/resolve")
def resolve_listing_report(
    report_id: int,
    payload: ReportResolution,
    actor: models.User = Depends(require_moderator),
    db: Session = Depends(get_db),
):
    report = db.get(models.ListingReport, report_id)
    if report is None or report.status != "Open":
        raise HTTPException(status_code=404, detail="Open listing report not found")

    listing_id = report.listing_id
    if payload.action == "Remove Listing":
        if listing_id is not None:
            listing = db.get(models.Listing, listing_id)
            if listing is not None:
                listing.listing_status = "Removed"
    report.status = "Resolved"
    report.reviewed_by = actor.user_id
    report.resolved_at = datetime.now(timezone.utc)
    db.add(models.AdminLog(
        actor_id=actor.user_id,
        target_item_id=listing_id,
        action_taken=f"Listing Report: {payload.action}",
        reason=payload.reason.strip(),
    ))
    db.commit()
    return {"report_id": report_id, "status": report.status, "action": payload.action}


@app.get("/admin/logs")
def admin_audit_logs(
    actor: models.User = Depends(require_moderator),
    db: Session = Depends(get_db),
    limit: int = Query(100, ge=1, le=500),
):
    rows = db.execute(
        select(models.AdminLog, models.User.full_name)
        .join(models.User, models.User.user_id == models.AdminLog.actor_id)
        .order_by(models.AdminLog.logged_at.desc())
        .limit(limit)
    ).all()
    return {
        "logs": [
            {
                "log_id": log.log_id,
                "actor_id": log.actor_id,
                "actor_name": actor_name,
                "target_user_id": log.target_user_id,
                "target_item_id": log.target_item_id,
                "action_taken": log.action_taken,
                "reason": log.reason,
                "logged_at": log.logged_at,
            }
            for log, actor_name in rows
        ]
    }


@app.post("/listings")
async def create_listing(
    payload: ListingCreate,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    if len(payload.description.strip()) <= 20:
        raise HTTPException(status_code=422, detail="Description must be more than 20 characters")
    if len(payload.image_paths) < 2:
        raise HTTPException(status_code=422, detail="At least two images are required")
    if not all(validate_jpg_png(path) for path in payload.image_paths):
        raise HTTPException(status_code=422, detail="Both item images must be JPG or PNG")

    point = from_shape(Point(payload.longitude, payload.latitude), srid=4326)
    listing = models.Listing(
        owner_id=user.user_id,
        title=payload.title.strip(),
        description=payload.description.strip(),
        category=payload.category,
        item_condition=payload.item_condition,
        geo_location=point,
        image_path_1=payload.image_paths[0],
        image_path_2=payload.image_paths[1],
        desired_exchange=payload.desired_exchange,
        listing_status="Available",
    )
    db.add(listing)
    db.commit()
    db.refresh(listing)
    from watchlists import scan_listing_watchlists

    await scan_listing_watchlists(listing.item_id, db)
    return listing_response(db, listing)


@app.get("/listings")
def list_my_listings(
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    listings = db.scalars(select(models.Listing).where(models.Listing.owner_id == user.user_id)).all()
    return {"items": [listing_response(db, listing) for listing in listings]}


@app.get("/transactions")
def list_transactions(
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    rows = db.scalars(
        select(models.Transaction)
        .where(
            (models.Transaction.sender_id == user.user_id)
            | (models.Transaction.receiver_id == user.user_id)
        )
        .order_by(models.Transaction.created_at.desc())
    ).all()
    transactions = []
    for row in rows:
        item_a = db.get(models.Listing, row.item_a_id)
        item_b = db.get(models.Listing, row.item_b_id)
        transactions.append({
            "trans_id": row.trans_id,
            "sender_id": row.sender_id,
            "receiver_id": row.receiver_id,
            "item_a_id": row.item_a_id,
            "item_b_id": row.item_b_id,
            "offered_item": item_a.title if item_a else "Unavailable item",
            "target_item": item_b.title if item_b else "Unavailable item",
            "trans_status": row.trans_status,
        })
    return {"transactions": transactions}


@app.get("/listings/{item_id}")
def get_listing(item_id: int, db: Session = Depends(get_db)):
    listing = db.get(models.Listing, item_id)
    if listing is None:
        raise HTTPException(status_code=404, detail="Listing not found")
    result = listing_response(db, listing)
    result["latitude"], result["longitude"] = fuzz_coordinates(
        result["latitude"], result["longitude"], listing.item_id
    )
    return result


@app.put("/listings/{item_id}")
def update_listing(
    item_id: int,
    payload: ListingUpdate,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    listing = db.get(models.Listing, item_id)
    if listing is None:
        raise HTTPException(status_code=404, detail="Listing not found")
    if listing.owner_id != user.user_id:
        raise HTTPException(status_code=403, detail="Cannot edit another user's listing")
    if payload.description is not None and len(payload.description.strip()) <= 20:
        raise HTTPException(status_code=422, detail="Description must be more than 20 characters")

    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(listing, field, value)
    listing.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(listing)
    return listing_response(db, listing)


@app.delete("/listings/{item_id}")
def delete_listing(
    item_id: int,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    listing = db.get(models.Listing, item_id)
    if listing is None:
        raise HTTPException(status_code=404, detail="Listing not found")
    if listing.owner_id != user.user_id:
        raise HTTPException(status_code=403, detail="Cannot delete another user's listing")
    db.delete(listing)
    db.commit()
    return {"deleted": True, "item_id": item_id}


def listing_response(db: Session, listing: models.Listing) -> dict:
    longitude, latitude = db.execute(
        select(
            func.ST_X(listing.geo_location.cast(Geometry)),
            func.ST_Y(listing.geo_location.cast(Geometry)),
        )
    ).one()
    return {
        "item_id": listing.item_id,
        "id": str(listing.item_id),
        "owner_id": listing.owner_id,
        "title": listing.title,
        "category": listing.category,
        "condition": listing.item_condition,
        "description": listing.description,
        "desiredExchange": listing.desired_exchange,
        "imageName": listing.image_path_1,
        "image_paths": [listing.image_path_1, listing.image_path_2],
        "listing_status": listing.listing_status,
        "latitude": float(latitude),
        "longitude": float(longitude),
    }


def fuzz_coordinates(latitude: float, longitude: float, item_id: int) -> tuple[float, float]:
    secret = settings.jwt_secret.encode("utf-8")
    digest = hmac.new(secret, f"listing:{item_id}".encode("ascii"), hashlib.sha256).digest()
    angle = int.from_bytes(digest[:8], "big") / (2**64) * math.tau
    distance_meters = 100 + int.from_bytes(digest[8:12], "big") / (2**32) * 200
    latitude += math.cos(angle) * distance_meters / 111_320
    longitude += math.sin(angle) * distance_meters / (
        111_320 * max(abs(math.cos(math.radians(latitude))), 0.01)
    )
    longitude = (longitude + 180) % 360 - 180
    latitude = max(-90, min(90, latitude))
    return round(latitude, 6), round(longitude, 6)


@app.get("/discover")
def discover(
    latitude: float = Query(..., ge=-90, le=90),
    longitude: float = Query(..., ge=-180, le=180),
    radius_km: float = Query(5.0, gt=0, le=500),
    category: str | None = None,
    condition: str | None = None,
    db: Session = Depends(get_db),
):
    origin = from_shape(Point(longitude, latitude), srid=4326)
    statement = (
        select(
            models.Listing,
            func.ST_Distance(models.Listing.geo_location, origin).label("distance_meters"),
        )
        .where(models.Listing.listing_status == "Available")
        .where(func.ST_DWithin(models.Listing.geo_location, origin, radius_km * 1000))
    )
    if category:
        statement = statement.where(models.Listing.category == category)
    if condition:
        statement = statement.where(models.Listing.item_condition == condition)

    rows = db.execute(statement.order_by("distance_meters")).all()
    results = []
    for listing, distance in rows:
        item = listing_response(db, listing)
        item["distance_meters"] = round(float(distance), 2)
        item["latitude"], item["longitude"] = fuzz_coordinates(
            item["latitude"], item["longitude"], listing.item_id
        )
        results.append(item)
    return {"items": results, "radius_km": radius_km}


@app.put("/users/location")
def update_location(
    latitude: float = Query(..., ge=-90, le=90),
    longitude: float = Query(..., ge=-180, le=180),
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    user.geo_location = from_shape(Point(longitude, latitude), srid=4326)
    user.location_updated_at = datetime.now(timezone.utc)
    db.commit()
    return {"latitude": latitude, "longitude": longitude, "updated": True}


from negotiation import router as negotiation_router
from watchlists import router as watchlist_router

app.include_router(watchlist_router)
app.include_router(negotiation_router)


@app.get("/matches")
def list_match_history(
    user: models.User = Depends(current_user),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        select(models.MatchHistory, models.Listing)
        .join(models.Listing, models.MatchHistory.listing_id == models.Listing.item_id)
        .where(models.MatchHistory.user_id == user.user_id)
        .order_by(models.MatchHistory.matched_at.desc())
    ).all()
    return {
        "matches": [
            {
                "match_id": match.match_id,
                "item_id": listing.item_id,
                "title": listing.title,
                "distance_meters": match.distance_meters,
                "matched_at": match.matched_at,
                "notification_sent": match.notification_sent,
            }
            for match, listing in rows
        ]
    }

