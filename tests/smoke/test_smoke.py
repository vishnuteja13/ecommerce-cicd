"""
Smoke tests — run after staging deploy in Jenkins pipeline
Usage: ENVIRONMENT=staging pytest tests/smoke/ -v
"""
import pytest
import requests
import os

BASE_URL = {
    "dev":     "http://localhost",
    "staging": "http://staging.ecommerce.internal",
    "prod":    "http://api.ecommerce.internal"
}.get(os.environ.get("ENVIRONMENT", "staging"), "http://localhost")

TIMEOUT = 10


class TestHealthChecks:
    def test_user_service_health(self):
        r = requests.get(f"{BASE_URL}/api/users/health", timeout=TIMEOUT)
        assert r.status_code == 200
        assert r.json().get("status") == "healthy"

    def test_product_service_health(self):
        r = requests.get(f"{BASE_URL}/api/products/health", timeout=TIMEOUT)
        assert r.status_code == 200

    def test_order_service_health(self):
        r = requests.get(f"{BASE_URL}/api/orders/health", timeout=TIMEOUT)
        assert r.status_code == 200

    def test_payment_service_health(self):
        r = requests.get(f"{BASE_URL}/api/payments/health", timeout=TIMEOUT)
        assert r.status_code == 200

    def test_cart_service_health(self):
        r = requests.get(f"{BASE_URL}/api/cart/health", timeout=TIMEOUT)
        assert r.status_code == 200


class TestCriticalFlows:
    def test_products_list_returns_200(self):
        r = requests.get(f"{BASE_URL}/api/products", timeout=TIMEOUT)
        assert r.status_code == 200
        assert isinstance(r.json(), list)

    def test_register_and_login(self):
        import uuid
        email = f"smoke_{uuid.uuid4().hex[:8]}@test.com"
        reg = requests.post(f"{BASE_URL}/api/users/register",
                            json={"email": email, "password": "Test@1234", "full_name": "Smoke Test"},
                            timeout=TIMEOUT)
        assert reg.status_code == 201

        login = requests.post(f"{BASE_URL}/api/users/login",
                              json={"email": email, "password": "Test@1234"},
                              timeout=TIMEOUT)
        assert login.status_code == 200
        assert "access_token" in login.json()

    def test_nginx_gateway_reachable(self):
        r = requests.get(f"{BASE_URL}/health", timeout=TIMEOUT)
        assert r.status_code == 200
