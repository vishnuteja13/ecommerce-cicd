from flask import Flask, request, jsonify
from flask_sqlalchemy import SQLAlchemy
from flask_jwt_extended import JWTManager, jwt_required
from prometheus_flask_exporter import PrometheusMetrics
import os, logging, redis, json

app = Flask(__name__)
app.config['SQLALCHEMY_DATABASE_URI'] = os.environ.get('DATABASE_URL', 'postgresql://user:password@postgres:5432/ecommerce')
app.config['JWT_SECRET_KEY'] = os.environ.get('JWT_SECRET_KEY', 'super-secret-change-in-prod')
app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False

db = SQLAlchemy(app)
jwt = JWTManager(app)
metrics = PrometheusMetrics(app)
redis_client = redis.Redis(host=os.environ.get('REDIS_HOST', 'redis'), port=6379, decode_responses=True)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


class Product(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(200), nullable=False)
    description = db.Column(db.Text)
    price = db.Column(db.Float, nullable=False)
    stock = db.Column(db.Integer, default=0)
    category = db.Column(db.String(100))
    image_url = db.Column(db.String(500))
    is_active = db.Column(db.Boolean, default=True)

    def to_dict(self):
        return {
            'id': self.id, 'name': self.name, 'description': self.description,
            'price': self.price, 'stock': self.stock, 'category': self.category,
            'image_url': self.image_url, 'is_active': self.is_active
        }


@app.route('/health', methods=['GET'])
def health():
    return jsonify({'status': 'healthy', 'service': 'product-service'}), 200


@app.route('/api/products', methods=['GET'])
def get_products():
    cache_key = 'products:all'
    cached = redis_client.get(cache_key)
    if cached:
        return jsonify(json.loads(cached)), 200
    products = Product.query.filter_by(is_active=True).all()
    result = [p.to_dict() for p in products]
    redis_client.setex(cache_key, 300, json.dumps(result))
    return jsonify(result), 200


@app.route('/api/products/<int:product_id>', methods=['GET'])
def get_product(product_id):
    cache_key = f'product:{product_id}'
    cached = redis_client.get(cache_key)
    if cached:
        return jsonify(json.loads(cached)), 200
    product = Product.query.get_or_404(product_id)
    result = product.to_dict()
    redis_client.setex(cache_key, 300, json.dumps(result))
    return jsonify(result), 200


@app.route('/api/products', methods=['POST'])
@jwt_required()
def create_product():
    data = request.get_json()
    product = Product(**data)
    db.session.add(product)
    db.session.commit()
    redis_client.delete('products:all')
    return jsonify(product.to_dict()), 201


@app.route('/api/products/<int:product_id>/stock', methods=['PATCH'])
@jwt_required()
def update_stock(product_id):
    product = Product.query.get_or_404(product_id)
    data = request.get_json()
    product.stock = data['stock']
    db.session.commit()
    redis_client.delete(f'product:{product_id}')
    redis_client.delete('products:all')
    return jsonify(product.to_dict()), 200


@app.route('/api/products/category/<string:category>', methods=['GET'])
def get_by_category(category):
    products = Product.query.filter_by(category=category, is_active=True).all()
    return jsonify([p.to_dict() for p in products]), 200


if __name__ == '__main__':
    with app.app_context():
        db.create_all()
    app.run(host='0.0.0.0', port=5002, debug=False)
