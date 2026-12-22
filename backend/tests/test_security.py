import pytest
from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials

import database
import security
from security import (
    aes_decrypt,
    aes_encrypt,
    create_access_token,
    hash_password,
    validate_jpg_png,
    validate_password,
    validate_phone,
    verify_password,
)


def test_registration_validation():
    assert validate_phone("03001234567")
    assert not validate_phone("3001234567")
    assert not validate_phone("٠٣٠٠١٢٣٤٥٦٧")
    assert validate_password("Password1")
    assert not validate_password("password")
    assert validate_jpg_png("profile.jpg")
    assert validate_jpg_png("profile.PNG")
    assert not validate_jpg_png("profile.gif")


def test_password_hash_and_aes_helpers():
    password_hash = hash_password("Password1")
    assert password_hash != "Password1"
    assert verify_password("Password1", password_hash)
    encrypted = aes_encrypt("Model Town, Lahore")
    assert encrypted.startswith("aesgcm:")
    assert encrypted != "Model Town, Lahore"
    assert aes_decrypt(encrypted) == "Model Town, Lahore"


def test_verified_access_uses_current_database_status(monkeypatch):
    class User:
        user_id = 42
        profile_status = "Verified"

    user = User()

    class FakeDb:
        def get(self, model, user_id):
            assert user_id == user.user_id
            return user

        def expunge(self, value):
            assert value is user

        def close(self):
            pass

    monkeypatch.setattr(database, "SessionLocal", FakeDb)
    credentials = HTTPAuthorizationCredentials(
        scheme="Bearer",
        credentials=create_access_token(user.user_id, "User"),
    )

    assert security.require_verified(credentials=credentials) is user

    user.profile_status = "Pending"
    with pytest.raises(HTTPException) as error:
        security.require_verified(credentials=credentials)
    assert error.value.status_code == 403
