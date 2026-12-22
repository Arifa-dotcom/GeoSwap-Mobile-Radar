import base64
import hashlib
import os
import re
from datetime import datetime, timedelta, timezone
from typing import Any

import jwt
from cryptography.fernet import Fernet
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from passlib.context import CryptContext
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from config import settings

password_context = CryptContext(schemes=["argon2", "bcrypt"], deprecated="auto")
security_scheme = HTTPBearer(auto_error=False)


def hash_password(password: str) -> str:
    return password_context.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    return password_context.verify(password, password_hash)


def validate_phone(phone: str) -> bool:
    return bool(re.fullmatch(r"[0-9]{11}", phone))


def validate_password(password: str) -> bool:
    return len(password) >= 8 and bool(re.search(r"[0-9]", password))


def validate_jpg_png(value: str) -> bool:
    return value.lower().rsplit("?", 1)[0].endswith((".jpg", ".jpeg", ".png"))


def create_access_token(user_id: int, role: str) -> str:
    payload = {
        "sub": str(user_id),
        "role": role,
        "exp": datetime.now(timezone.utc) + timedelta(hours=24),
        "iat": datetime.now(timezone.utc),
    }
    return jwt.encode(payload, settings.jwt_secret, algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> dict[str, Any]:
    return jwt.decode(token, settings.jwt_secret, algorithms=[settings.jwt_algorithm])


def _fernet() -> Fernet:
    digest = hashlib.sha256(settings.aes_key.encode("utf-8")).digest()
    return Fernet(base64.urlsafe_b64encode(digest))


def aes_encrypt(value: str) -> str:
    key = hashlib.sha256(settings.aes_key.encode("utf-8")).digest()
    nonce = os.urandom(12)
    ciphertext = AESGCM(key).encrypt(nonce, value.encode("utf-8"), None)
    return "aesgcm:" + base64.urlsafe_b64encode(nonce + ciphertext).decode("ascii")


def aes_decrypt(value: str) -> str:
    if value.startswith("aesgcm:"):
        key = hashlib.sha256(settings.aes_key.encode("utf-8")).digest()
        payload = base64.urlsafe_b64decode(value.removeprefix("aesgcm:"))
        return AESGCM(key).decrypt(payload[:12], payload[12:], None).decode("utf-8")
    return _fernet().decrypt(value.encode("ascii")).decode("utf-8")


def require_verified(
    credentials: HTTPAuthorizationCredentials | None = Depends(security_scheme),
) -> Any:
    from database import SessionLocal
    import models

    if credentials is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Please sign in first to continue.",
        )
    try:
        payload = decode_access_token(credentials.credentials)
        user_id = int(payload["sub"])
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Your session expired. Please sign in again") from exc
    db: Session = SessionLocal()
    try:
        user = db.get(models.User, user_id)
        if user is None:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Unknown user")
        if user.profile_status != "Verified":
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Verified account required")
        db.expunge(user)
        return user
    finally:
        db.close()

