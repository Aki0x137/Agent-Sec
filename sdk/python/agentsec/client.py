"""HTTP client for AgentSec control plane."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

@dataclass
class AgentSecClient:
    """Minimal client stub; TODO: add more methods"""
    base_url: str
    timeout: float = 30.0

    def health(self) -> None:
        with httpx.Client(base_url=self.base_url, timeout=self.timeout) as client:
            response = client.get("/health")
            response.raise_for_status()
            return response.json()