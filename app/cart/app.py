from flask import Flask, request, jsonify
from flask_jwt_extended import JWTManager, jwt_required, get_jwt_identity
from prometheus_flask_exporter import PrometheusMetrics
import os, logging, redis, json

app = Flask(__name__)
app.config['JWT_SECRET_KEY'] = os.environ.get('JWT_SECRET_KEY', 'super-secret-change-in-prod')

jwt = JWTManager(app)
metrics = PrometheusMetrics(app)
redis_client = redis.Redis(host=os.environ.get('REDIS_HOST', 'redis'), port=6379, decode_responses=True)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

CART_TTL = 86400  # 24 hours


def cart_key(user_id):
    return f"cart:{user_id}"


@app.route('/health', methods=['GET'])
def health():
    return jsonify({'status': 'healthy', 'service': 'cart-service'}), 200


@app.route('/api/cart', methods=['GET'])
@jwt_required()
def get_cart():
    user_id = get_jwt_identity()
    raw = redis_client.get(cart_key(user_id))
    cart = json.loads(raw) if raw else []
    return jsonify({'user_id': user_id, 'items': cart, 'item_count': len(cart)}), 200


@app.route('/api/cart/add', methods=['POST'])
@jwt_required()
def add_to_cart():
    user_id = get_jwt_identity()
    data = request.get_json()
    raw = redis_client.get(cart_key(user_id))
    cart = json.loads(raw) if raw else []
    for item in cart:
        if item['product_id'] == data['product_id']:
            item['quantity'] += data.get('quantity', 1)
            break
    else:
        cart.append({'product_id': data['product_id'], 'quantity': data.get('quantity', 1), 'name': data.get('name', ''), 'price': data.get('price', 0)})
    redis_client.setex(cart_key(user_id), CART_TTL, json.dumps(cart))
    return jsonify({'user_id': user_id, 'items': cart}), 200


@app.route('/api/cart/remove/<int:product_id>', methods=['DELETE'])
@jwt_required()
def remove_from_cart(product_id):
    user_id = get_jwt_identity()
    raw = redis_client.get(cart_key(user_id))
    cart = json.loads(raw) if raw else []
    cart = [item for item in cart if item['product_id'] != product_id]
    redis_client.setex(cart_key(user_id), CART_TTL, json.dumps(cart))
    return jsonify({'user_id': user_id, 'items': cart}), 200


@app.route('/api/cart/clear', methods=['DELETE'])
@jwt_required()
def clear_cart():
    user_id = get_jwt_identity()
    redis_client.delete(cart_key(user_id))
    return jsonify({'message': 'Cart cleared'}), 200


if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5005, debug=False)
