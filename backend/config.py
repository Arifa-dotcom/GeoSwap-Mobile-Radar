import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    database_url: str = os.getenv(
        "DATABASE_URL",
        "postgresql://geoswap:change-me@localhost:5432/geoswap",
    )
    jwt_secret: str = os.getenv("JWT_SECRET", "development-only-secret-change-me")
    jwt_algorithm: str = os.getenv("JWT_ALGORITHM", "HS256")
    aes_key: str = os.getenv(
        "AES256_KEY",
        "replace-with-a-32-byte-base64-key",
    )


settings = Settings()

