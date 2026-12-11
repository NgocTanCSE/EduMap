# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

from pydantic import BaseModel
from typing import Optional, List
from enum import Enum

class ModerationAction(str, Enum):
    APPROVED = "approved"
    AUTO_REJECTED = "auto_rejected"

class ModerationRequest(BaseModel):
    content: str
    content_type: Optional[str] = "text"
    user_id: Optional[str] = None

class ModerationResult(BaseModel):
    action: ModerationAction
    confidence: float
    flags: List[str]
    explanation: Optional[str] = None

class ModerationResponse(BaseModel):
    status: str
    result: ModerationResult
    timestamp: str
