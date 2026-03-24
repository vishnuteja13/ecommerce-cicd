from flask import Flask, request, jsonify
from flask_sqlalchemy import SQLAlchemy
from flask_jwt_extended import JWTManager, jwt_required, get_jwt_identity
from prometheus_flask_exporter import PrometheusMetrics
import os, logging, uuid
from datetime import datetime

app = Flask(__name__)
app.config['SQLALCHEMY_DATABASE_URI'] = os.environ.get('DATABASE_URL', 'postgresql://user:password@postgres:5432/ecommerce')
app.config['JWT_SECRET_KEY'] = os.environ.get('JWT_SECRET_KEY', 'super-secret-change-in-prod')
app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False

db = SQLAlchemy(app)
jwt = JWTManager(app)
metrics = PrometheusMetrics(app)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


class Payment(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    order_id = db.Column(db.Integer, nullable=False)
    user_id = db.Column(db.Integer, nullable=False)
    amount = db.Column(db.Float, nullable=False)
    status = db.Column(db.String(50), default='pending')
    transaction_id = db.Column(db.String(100), unique=True)
    payment_method = db.Column(db.String(50))
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            'id': self.id, 'order_id': self.order_id, 'user_id': self.user_id,
            'amount': self.amount, 'status': self.status,
            'transaction_id': self.transaction_id,
            'payment_method': self.payment_method,
            'created_at': self.created_at.isoformat()
        }


@app.route('/health', methods=['GET'])
def health():
    return jsonify({'status': 'healthy', 'service': 'payment-service'}), 200


@app.route('/api/payments/process', methods=['POST'])
@jwt_required()
def process_payment():
    user_id = get_jwt_identity()
    data = request.get_json()
    transaction_id = str(uuid.uuid4())
    # Simulated payment gateway logic
    payment = Payment(
        order_id=data['order_id'],
        user_id=user_id,
        amount=data['amount'],
        status='success',
        transaction_id=transaction_id,
        payment_method=data.get('payment_method', 'card')
    )
    db.session.add(payment)
    db.session.commit()
    logger.info(f"Payment processed: order={data['order_id']}, txn={transaction_id}, amount={data['amount']}")
    return jsonify(payment.to_dict()), 201


@app.route('/api/payments/order/<int:order_id>', methods=['GET'])
@jwt_required()
def get_payment_by_order(order_id):
    payment = Payment.query.filter_by(order_id=order_id).first_or_404()
    return jsonify(payment.to_dict()), 200


@app.route('/api/payments/<int:payment_id>/refund', methods=['POST'])
@jwt_required()
def refund(payment_id):
    payment = Payment.query.get_or_404(payment_id)
    payment.status = 'refunded'
    db.session.commit()
    return jsonify(payment.to_dict()), 200


if __name__ == '__main__':
    with app.app_context():
        db.create_all()
    app.run(host='0.0.0.0', port=5004, debug=False)
