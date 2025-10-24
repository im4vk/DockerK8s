"""
Service A - User Session Management Service
Provides session management, user authentication, and communicates with Service B
"""
from flask import Flask, request, jsonify, session
from flask_cors import CORS
import redis
import os
import uuid
import requests
from datetime import datetime, timedelta
import logging

app = Flask(__name__)
app.secret_key = os.environ.get('SECRET_KEY', 'dev-secret-key-change-in-prod')
CORS(app)

# Configure Redis for session storage
REDIS_HOST = os.environ.get('REDIS_HOST', 'localhost')
REDIS_PORT = int(os.environ.get('REDIS_PORT', 6379))
SERVICE_B_URL = os.environ.get('SERVICE_B_URL', 'http://localhost:3001')

# Initialize Redis client
redis_client = redis.Redis(
    host=REDIS_HOST,
    port=REDIS_PORT,
    decode_responses=True,
    socket_connect_timeout=5
)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Health check endpoint
@app.route('/health', methods=['GET'])
def health():
    try:
        redis_client.ping()
        redis_status = "healthy"
    except Exception as e:
        redis_status = f"unhealthy: {str(e)}"
    
    return jsonify({
        'service': 'service-a',
        'status': 'healthy',
        'redis': redis_status,
        'timestamp': datetime.utcnow().isoformat()
    }), 200

# Create a new session
@app.route('/api/session/create', methods=['POST'])
def create_session():
    try:
        data = request.get_json() or {}
        username = data.get('username', 'anonymous')
        
        session_id = str(uuid.uuid4())
        session_data = {
            'session_id': session_id,
            'username': username,
            'created_at': datetime.utcnow().isoformat(),
            'last_accessed': datetime.utcnow().isoformat(),
            'request_count': 0
        }
        
        # Store session in Redis with 1 hour expiry
        redis_client.setex(
            f"session:{session_id}",
            timedelta(hours=1),
            str(session_data)
        )
        
        logger.info(f"Session created: {session_id} for user: {username}")
        
        return jsonify({
            'success': True,
            'session_id': session_id,
            'message': 'Session created successfully',
            'data': session_data
        }), 201
    
    except Exception as e:
        logger.error(f"Error creating session: {str(e)}")
        return jsonify({'success': False, 'error': str(e)}), 500

# Get session information
@app.route('/api/session/<session_id>', methods=['GET'])
def get_session(session_id):
    try:
        session_data = redis_client.get(f"session:{session_id}")
        
        if not session_data:
            return jsonify({
                'success': False,
                'message': 'Session not found or expired'
            }), 404
        
        # Update last accessed time
        import ast
        session_dict = ast.literal_eval(session_data)
        session_dict['last_accessed'] = datetime.utcnow().isoformat()
        session_dict['request_count'] = int(session_dict.get('request_count', 0)) + 1
        
        redis_client.setex(
            f"session:{session_id}",
            timedelta(hours=1),
            str(session_dict)
        )
        
        return jsonify({
            'success': True,
            'data': session_dict
        }), 200
    
    except Exception as e:
        logger.error(f"Error retrieving session: {str(e)}")
        return jsonify({'success': False, 'error': str(e)}), 500

# Delete session
@app.route('/api/session/<session_id>', methods=['DELETE'])
def delete_session(session_id):
    try:
        result = redis_client.delete(f"session:{session_id}")
        
        if result:
            logger.info(f"Session deleted: {session_id}")
            return jsonify({
                'success': True,
                'message': 'Session deleted successfully'
            }), 200
        else:
            return jsonify({
                'success': False,
                'message': 'Session not found'
            }), 404
    
    except Exception as e:
        logger.error(f"Error deleting session: {str(e)}")
        return jsonify({'success': False, 'error': str(e)}), 500

# Call Service B to process data
@app.route('/api/process-data', methods=['POST'])
def process_data():
    try:
        data = request.get_json()
        session_id = data.get('session_id')
        payload = data.get('payload', {})
        
        # Verify session exists
        if session_id:
            session_data = redis_client.get(f"session:{session_id}")
            if not session_data:
                return jsonify({
                    'success': False,
                    'message': 'Invalid session'
                }), 401
        
        # Call Service B
        logger.info(f"Calling Service B at {SERVICE_B_URL}/api/process")
        response = requests.post(
            f"{SERVICE_B_URL}/api/process",
            json={
                'session_id': session_id,
                'data': payload,
                'timestamp': datetime.utcnow().isoformat()
            },
            timeout=5
        )
        
        if response.status_code == 200:
            service_b_response = response.json()
            logger.info(f"Service B responded successfully")
            
            return jsonify({
                'success': True,
                'message': 'Data processed by Service B',
                'service_a_timestamp': datetime.utcnow().isoformat(),
                'service_b_response': service_b_response
            }), 200
        else:
            return jsonify({
                'success': False,
                'message': 'Service B returned error',
                'error': response.text
            }), response.status_code
    
    except requests.exceptions.RequestException as e:
        logger.error(f"Error calling Service B: {str(e)}")
        return jsonify({
            'success': False,
            'error': 'Failed to communicate with Service B',
            'details': str(e)
        }), 503
    
    except Exception as e:
        logger.error(f"Error processing data: {str(e)}")
        return jsonify({'success': False, 'error': str(e)}), 500

# Get all active sessions (for demo purposes)
@app.route('/api/sessions', methods=['GET'])
def get_all_sessions():
    try:
        keys = redis_client.keys("session:*")
        sessions = []
        
        for key in keys:
            session_data = redis_client.get(key)
            if session_data:
                import ast
                sessions.append(ast.literal_eval(session_data))
        
        return jsonify({
            'success': True,
            'count': len(sessions),
            'sessions': sessions
        }), 200
    
    except Exception as e:
        logger.error(f"Error retrieving sessions: {str(e)}")
        return jsonify({'success': False, 'error': str(e)}), 500

# Test inter-pod communication
@app.route('/api/pod-info', methods=['GET'])
def pod_info():
    return jsonify({
        'service': 'service-a',
        'pod_name': os.environ.get('HOSTNAME', 'unknown'),
        'pod_ip': os.environ.get('POD_IP', 'unknown'),
        'node_name': os.environ.get('NODE_NAME', 'unknown'),
        'namespace': os.environ.get('NAMESPACE', 'default'),
        'timestamp': datetime.utcnow().isoformat()
    }), 200

if __name__ == '__main__':
    port = int(os.environ.get('PORT', 5000))
    logger.info(f"Starting Service A on port {port}")
    logger.info(f"Redis host: {REDIS_HOST}:{REDIS_PORT}")
    logger.info(f"Service B URL: {SERVICE_B_URL}")
    app.run(host='0.0.0.0', port=port, debug=False)

