from collections import defaultdict
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, WebSocket, WebSocketDisconnect
from sqlalchemy import select
from sqlalchemy.orm import Session

import models
from database import get_db, SessionLocal
from schemas import ChatMessageCreate, ProposalAction, ProposalCreate
from security import aes_encrypt, decode_access_token, require_verified

router = APIRouter(prefix="/transactions", tags=["negotiation"])
connections: dict[int, set[WebSocket]] = defaultdict(set)


def _lock_swap_items(db: Session, item_a_id: int, item_b_id: int):
    items = db.scalars(
        select(models.Listing)
        .where(models.Listing.item_id.in_([item_a_id, item_b_id]))
        .order_by(models.Listing.item_id)
        .with_for_update()
    ).all()
    by_id = {item.item_id: item for item in items}
    if len(by_id) != 2:
        raise HTTPException(status_code=404, detail="One or more listing items were not found")
    if any(by_id[item_id].listing_status != "Available" for item_id in (item_a_id, item_b_id)):
        raise HTTPException(status_code=409, detail="One or both listing items are not available")
    return by_id


def find_three_way_loop(db: Session, user_id: int) -> list[list[int]] | None:
    transactions = db.scalars(
        select(models.Transaction).where(models.Transaction.trans_status == "Accepted")
    ).all()
    edges: dict[int, list[tuple[int, int]]] = defaultdict(list)
    for trade in transactions:
        a = db.get(models.Listing, trade.item_a_id)
        b = db.get(models.Listing, trade.item_b_id)
        if a and b:
            edges[a.owner_id].append((b.owner_id, b.item_id))

    for owner, destinations in edges.items():
        for next_owner, _ in destinations:
            for next_destination, _ in edges.get(next_owner, []):
                for final_owner, final_item in edges.get(next_destination, []):
                    if final_owner == owner:
                        return [
                            [owner, next_owner, next_destination],
                            [next_owner, next_destination, final_owner],
                        ]
    return None


@router.post("")
def create_proposal(
    payload: ProposalCreate,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    items = _lock_swap_items(db, payload.item_a_id, payload.item_b_id)
    if items[payload.item_a_id].owner_id != user.user_id:
        raise HTTPException(status_code=403, detail="You can only offer your own inventory item")
    if items[payload.item_b_id].owner_id != payload.receiver_id:
        raise HTTPException(status_code=422, detail="Target item does not belong to receiver")

    trade = models.Transaction(
        sender_id=user.user_id,
        receiver_id=payload.receiver_id,
        item_a_id=payload.item_a_id,
        item_b_id=payload.item_b_id,
        trans_status="Pending",
    )
    db.add(trade)
    db.commit()
    db.refresh(trade)
    return {
        "trans_id": trade.trans_id,
        "status": trade.trans_status,
        "item_a_id": trade.item_a_id,
        "item_b_id": trade.item_b_id,
        "note": payload.note,
    }


@router.post("/{trans_id}/accept")
def accept_proposal(
    trans_id: int,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    trade = db.get(models.Transaction, trans_id)
    if trade is None:
        raise HTTPException(status_code=404, detail="Proposal not found")
    if trade.receiver_id != user.user_id:
        raise HTTPException(status_code=403, detail="Only the receiver can accept")
    if trade.trans_status != "Pending":
        raise HTTPException(status_code=409, detail="Only pending proposals can be accepted")

    items = _lock_swap_items(db, trade.item_a_id, trade.item_b_id)
    trade.trans_status = "Accepted"
    items[trade.item_a_id].listing_status = "Reserved"
    items[trade.item_b_id].listing_status = "Reserved"
    trade.updated_at = datetime.now(timezone.utc)
    db.commit()
    return {"trans_id": trans_id, "status": "Accepted"}


@router.post("/{trans_id}/decline")
def decline_proposal(
    trans_id: int,
    payload: ProposalAction,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    trade = db.get(models.Transaction, trans_id)
    if trade is None:
        raise HTTPException(status_code=404, detail="Proposal not found")
    if trade.receiver_id != user.user_id:
        raise HTTPException(status_code=403, detail="Only the receiver can decline")

    trade.trans_status = "Declined"
    trade.updated_at = datetime.now(timezone.utc)
    alternative = find_three_way_loop(db, user.user_id)
    db.commit()
    return {
        "trans_id": trans_id,
        "status": "Declined",
        "reason": payload.reason,
        "three_way_alternatives": alternative,
    }


@router.post("/{trans_id}/counter")
def counter_offer(
    trans_id: int,
    payload: ProposalCreate,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    trade = db.get(models.Transaction, trans_id)
    if trade is None:
        raise HTTPException(status_code=404, detail="Proposal not found")
    if trade.receiver_id != user.user_id:
        raise HTTPException(status_code=403, detail="Only the receiver can counter-offer")
    trade.trans_status = "Declined"
    db.flush()
    return create_proposal(payload, user, db)


@router.post("/{trans_id}/messages")
def send_message(
    trans_id: int,
    payload: ChatMessageCreate,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    trade = db.get(models.Transaction, trans_id)
    if trade is None:
        raise HTTPException(status_code=404, detail="Proposal not found")
    if user.user_id not in (trade.sender_id, trade.receiver_id):
        raise HTTPException(status_code=403, detail="Not a participant")
    message = models.ChatMessage(
        trans_id=trans_id,
        sender_id=user.user_id,
        content=aes_encrypt(payload.content),
    )
    db.add(message)
    db.commit()
    db.refresh(message)
    return {"msg_id": message.msg_id, "trans_id": trans_id, "sender_id": user.user_id, "sent_at": message.sent_at}


@router.get("/{trans_id}/messages")
def list_messages(
    trans_id: int,
    user: models.User = Depends(require_verified),
    db: Session = Depends(get_db),
):
    trade = db.get(models.Transaction, trans_id)
    if trade is None:
        raise HTTPException(status_code=404, detail="Proposal not found")
    if user.user_id not in (trade.sender_id, trade.receiver_id):
        raise HTTPException(status_code=403, detail="Not a participant")
    messages = db.scalars(
        select(models.ChatMessage).where(models.ChatMessage.trans_id == trans_id).order_by(models.ChatMessage.sent_at)
    ).all()
    return {
        "messages": [
            {
                "msg_id": message.msg_id,
                "sender_id": message.sender_id,
                "content": models_chat_content(message.content),
                "sent_at": message.sent_at,
            }
            for message in messages
        ]
    }


def models_chat_content(content: str) -> str:
    from security import aes_decrypt
    try:
        return aes_decrypt(content)
    except Exception:
        return content


@router.websocket("/ws/{trans_id}")
async def transaction_websocket(websocket: WebSocket, trans_id: int):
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
        trade = db.get(models.Transaction, trans_id)
        if trade is None or user_id not in (trade.sender_id, trade.receiver_id):
            await websocket.close(code=1008)
            return
    finally:
        db.close()

    await websocket.accept()
    connections[trans_id].add(websocket)
    try:
        while True:
            payload = await websocket.receive_json()
            content = str(payload.get("content", "")).strip()
            if not content:
                continue
            db = SessionLocal()
            try:
                message = models.ChatMessage(
                    trans_id=trans_id,
                    sender_id=user_id,
                    content=aes_encrypt(content),
                )
                db.add(message)
                db.commit()
            finally:
                db.close()
            for connection in list(connections[trans_id]):
                await connection.send_json({
                    "trans_id": trans_id,
                    "sender_id": user_id,
                    "content": content,
                    "sent_at": datetime.now(timezone.utc).isoformat(),
                })
    except WebSocketDisconnect:
        connections[trans_id].discard(websocket)
