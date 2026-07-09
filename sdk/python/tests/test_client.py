"""Tests for AgentSec Python SDK."""

from agentsec.client import AgentSecClient

def test_health():
    client = AgentSecClient(base_url="http://localhost:8443")
    assert client.base_url == "http://localhost:8443"