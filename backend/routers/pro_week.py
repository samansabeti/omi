"""The free Pro week for the app (see ``utils.pro_week``). The app asks only when it is on the test arm."""

from typing import Literal, Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field

from utils import pro_week
from utils.other import endpoints as auth

router = APIRouter()


class ProWeekResponse(BaseModel):
    state: Literal['unavailable', 'available', 'active', 'ended', 'kept'] = Field(
        description='available: may be started. kept: the account has a paid plan now.'
    )
    started_at: Optional[int] = Field(default=None, description='Unix seconds')
    ends_at: Optional[int] = Field(default=None, description='Unix seconds')
    transcription_seconds: Optional[int] = Field(default=None, description='Cloud transcription in the week so far')


class StartProWeekRequest(BaseModel):
    source: Literal['app_open', 'home_row', 'waiting_recording', 'phone_transcript'] = Field(
        description='Where the reader accepted the week'
    )


def _response(week: pro_week.ProWeek) -> ProWeekResponse:
    return ProWeekResponse(
        state=week.state,
        started_at=int(week.started_at.timestamp()) if week.started_at else None,
        ends_at=int(week.ends_at.timestamp()) if week.ends_at else None,
        transcription_seconds=week.transcription_seconds,
    )


@router.get('/v1/users/me/pro-week', response_model=ProWeekResponse, response_model_exclude_none=True)
def get_pro_week(uid: str = Depends(auth.get_current_user_uid)) -> ProWeekResponse:
    """The week as this reader has it now. Never starts one."""
    return _response(pro_week.status(uid))


@router.post('/v1/users/me/pro-week/start', response_model=ProWeekResponse, response_model_exclude_none=True)
def start_pro_week(body: StartProWeekRequest, uid: str = Depends(auth.get_current_user_uid)) -> ProWeekResponse:
    """Start the reader's one free week. Repeating it returns the running week."""
    return _response(pro_week.start(uid, source=body.source))
