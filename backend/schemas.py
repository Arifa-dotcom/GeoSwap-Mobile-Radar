from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field


class RegisterRequest(BaseModel):
    full_name: str = Field(min_length=3)
    phone_number: str
    password: str
    address: str = Field(min_length=5)
    display_picture: str


class LoginRequest(BaseModel):
    phone_number: str
    password: str


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    profile_status: str


class ListingCreate(BaseModel):
    title: str = Field(min_length=3)
    description: str
    category: str
    item_condition: str
    desired_exchange: str | None = None
    image_paths: list[str]
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)


class ListingUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=3)
    description: str | None = None
    category: str | None = None
    item_condition: str | None = None
    desired_exchange: str | None = None
    listing_status: Literal["Available", "Reserved", "Swapped"] | None = None


class ProposalCreate(BaseModel):
    receiver_id: int
    item_a_id: int
    item_b_id: int
    note: str | None = None


class ProposalAction(BaseModel):
    reason: str | None = None


class ChatMessageCreate(BaseModel):
    content: str = Field(min_length=1)


class WatchlistCreate(BaseModel):
    keyword: str | None = None
    category: str | None = None
    radius_meters: int = Field(default=10000, ge=1)


class ModerationAction(BaseModel):
    action: Literal["Approve", "Reject", "Suspend", "Request Re-upload"]
    reason: str
    target_item_id: int | None = None


class ListingReportCreate(BaseModel):
    reason: str = Field(min_length=3, max_length=2000)


class ReportResolution(BaseModel):
    action: Literal["Dismiss", "Remove Listing"]
    reason: str = Field(min_length=3, max_length=2000)

