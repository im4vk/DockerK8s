# Architecture Deep Dive

## System Overview

This demo implements a microservices architecture with the following components:

```
┌────────────────────────────────────────────────────────────────┐
│                        External Access                          │
│                   (LoadBalancer / Port 5000)                    │
└────────────────────────────────┬───────────────────────────────┘
                                 │
┌────────────────────────────────▼───────────────────────────────┐
│                    Kubernetes Service / Docker Network          │
│                          (service-a)                            │
└────────────────────────────────┬───────────────────────────────┘
                                 │
                    ┌────────────┴────────────┐
                    │                         │
         ┌──────────▼──────────┐   ┌─────────▼──────────┐
         │  Service A Pod 1    │   │  Service A Pod 2   │ ───┐
         │  (Flask/Python)     │   │  (Flask/Python)    │    │
         │  - Session Mgmt     │   │  - Session Mgmt    │    │
         │  - REST APIs        │   │  - REST APIs       │    │
         └──────────┬──────────┘   └─────────┬──────────┘    │
                    │                        │               │
                    └────────────┬───────────┘               │
                                 │                           │
                    ┌────────────▼────────────┐              │
                    │    Redis (Session DB)    │◄────────────┘
                    │    - In-Memory Store     │
                    │    - 1hr TTL             │
                    │    - Persistent Volume   │
                    └──────────────────────────┘
                                 
                    ┌─────────────────────────┐
                    │  Inter-Service Calls    │
                    │  (HTTP REST APIs)       │
                    └────────────┬────────────┘
                                 │
         ┌───────────────────────▼──────────────────────┐
         │         Kubernetes Service / Docker Network   │
         │                 (service-b)                   │
         └───────────────────────┬──────────────────────┘
                                 │
                    ┌────────────┴────────────┐
                    │                         │
         ┌──────────▼──────────┐   ┌─────────▼──────────┐
         │  Service B Pod 1    │   │  Service B Pod 2   │
         │  (Express/Node.js)  │   │  (Express/Node.js) │
         │  - Data Processing  │   │  - Data Processing │
         │  - Calculations     │   │  - Calculations    │
         └─────────────────────┘   └────────────────────┘
```

## Component Details

### Service A (Session Management Service)

**Technology:** Python 3.11 + Flask + Gunicorn  
**Port:** 5000  
**Replicas:** 3 (in Kubernetes)

**Responsibilities:**
- User session creation and management
- Session storage in Redis
- API gateway for client requests
- Calling Service B for data processing
- Health monitoring

**Key Endpoints:**
- `POST /api/session/create` - Create new session
- `GET /api/session/<id>` - Retrieve session
- `DELETE /api/session/<id>` - Delete session
- `POST /api/process-data` - Process data via Service B
- `GET /health` - Health check
- `GET /api/pod-info` - Pod metadata

**Environment Variables:**
- `REDIS_HOST` - Redis server hostname
- `REDIS_PORT` - Redis server port (default: 6379)
- `SERVICE_B_URL` - Service B endpoint URL
- `SECRET_KEY` - Flask secret key for sessions
- `PORT` - Server port (default: 5000)

### Service B (Data Processing Service)

**Technology:** Node.js 18 + Express  
**Port:** 3001  
**Replicas:** 3 (in Kubernetes)

**Responsibilities:**
- Data transformation and processing
- Statistical calculations
- Hash generation
- Calling Service A to verify sessions
- Health monitoring

**Key Endpoints:**
- `POST /api/process` - Process data payload
- `POST /api/calculate` - Calculate statistics
- `GET /api/verify-session/<id>` - Verify session with Service A
- `GET /health` - Health check
- `GET /api/pod-info` - Pod metadata

**Environment Variables:**
- `SERVICE_A_URL` - Service A endpoint URL
- `PORT` - Server port (default: 3001)

### Redis (Session Store)

**Technology:** Redis 7 Alpine  
**Port:** 6379  
**Replicas:** 1

**Responsibilities:**
- Centralized session storage
- In-memory key-value store
- 1-hour TTL on session keys
- Persistent storage via PVC

**Storage:**
- Key format: `session:<session_id>`
- Value: Serialized session data
- TTL: 3600 seconds (1 hour)

## Communication Patterns

### 1. Client → Service A
```
Client Request
    │
    └─► Service A LoadBalancer
            │
            ├─► Pod 1 (handles request)
            ├─► Pod 2
            └─► Pod 3
```

### 2. Service A → Redis
```
Service A Pod
    │
    ├─► GET session:abc123 (read)
    ├─► SETEX session:abc123 3600 {...} (write)
    └─► DEL session:abc123 (delete)
```

### 3. Service A → Service B
```
Service A Pod
    │
    └─► HTTP POST http://service-b:3001/api/process
            │
            └─► Service B ClusterIP Service
                    │
                    ├─► Pod 1 (processes request)
                    ├─► Pod 2
                    └─► Pod 3
```

### 4. Service B → Service A (Reverse)
```
Service B Pod
    │
    └─► HTTP GET http://service-a:5000/api/session/{id}
            │
            └─► Service A Service (internal)
                    │
                    └─► Any Service A Pod
```

## Networking

### Docker Compose
- **Bridge Network:** `demo-network`
- **Service Discovery:** Container names as hostnames
- **DNS Resolution:** Automatic via Docker DNS

**Example:**
- Service A can reach Service B at `http://service-b:3001`
- Service B can reach Service A at `http://service-a:5000`

### Kubernetes
- **Namespace:** `demo`
- **Service Discovery:** Kubernetes DNS
- **DNS Format:** `<service-name>.<namespace>.svc.cluster.local`

**Example:**
- Service A can reach Service B at:
  - `http://service-b:3001` (short form)
  - `http://service-b.demo.svc.cluster.local:3001` (full FQDN)

## Data Flow Example

### Creating and Processing a Session

```
1. Client → Service A
   POST /api/session/create {"username": "john"}
   
2. Service A → Redis
   SETEX session:abc123 3600 {"session_id": "abc123", "username": "john", ...}
   
3. Service A → Client
   {"success": true, "session_id": "abc123"}
   
4. Client → Service A
   POST /api/process-data {"session_id": "abc123", "payload": {...}}
   
5. Service A → Redis
   GET session:abc123  (verify session exists)
   
6. Service A → Service B
   POST /api/process {"session_id": "abc123", "data": {...}}
   
7. Service B processes data
   - Calculates hash
   - Adds metadata
   - Timestamps response
   
8. Service B → Service A
   {"success": true, "result": {...}}
   
9. Service A → Client
   {"success": true, "service_b_response": {...}}
```

## Scalability

### Horizontal Scaling

**Service A:**
```bash
kubectl scale deployment service-a -n demo --replicas=5
```
- Stateless design allows unlimited horizontal scaling
- Session state in Redis, not in pods
- Load balanced automatically

**Service B:**
```bash
kubectl scale deployment service-b -n demo --replicas=10
```
- Fully stateless
- CPU-intensive operations benefit from more replicas
- Independent scaling from Service A

**Redis:**
- Currently single instance
- Could be upgraded to Redis Cluster for HA
- Or use Redis Sentinel for automatic failover

### Load Balancing

**Docker Compose:**
- Docker's internal DNS round-robin
- Simple but effective for demo purposes

**Kubernetes:**
- kube-proxy handles load balancing
- iptables or IPVS mode
- Service endpoints updated automatically

## High Availability

### Current Setup
- **Service A:** 3 replicas (survives 2 pod failures)
- **Service B:** 3 replicas (survives 2 pod failures)
- **Redis:** 1 replica (single point of failure)

### Health Checks

**Liveness Probe:** Determines if pod should be restarted
```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 5000
  initialDelaySeconds: 30
  periodSeconds: 10
```

**Readiness Probe:** Determines if pod should receive traffic
```yaml
readinessProbe:
  httpGet:
    path: /health
    port: 5000
  initialDelaySeconds: 10
  periodSeconds: 5
```

### Failure Scenarios

**Pod Failure:**
1. Liveness probe fails
2. Kubernetes restarts pod
3. Other replicas continue serving traffic
4. Session data preserved in Redis

**Service A Complete Failure:**
- All Service A pods down
- Client requests fail
- Service B continues running
- Sessions preserved in Redis
- Automatic recovery when pods restart

**Redis Failure:**
- All sessions lost
- Services continue running
- New sessions can be created
- Existing operations using session IDs fail

## Security Considerations

### Secrets Management
- Sensitive data stored in Kubernetes Secrets
- Base64 encoded (not encrypted)
- Mounted as environment variables

### Network Policies (Not Implemented)
Could be added to restrict traffic:
```yaml
# Only allow Service A → Service B
# Only allow Services → Redis
# Deny all other traffic
```

### TLS (Not Implemented)
Production would require:
- HTTPS endpoints
- Service mesh (Istio) for mTLS
- Certificate management

## Resource Management

### Resource Requests (Minimum Guaranteed)
```yaml
requests:
  memory: "128Mi"
  cpu: "100m"
```

### Resource Limits (Maximum Allowed)
```yaml
limits:
  memory: "256Mi"
  cpu: "500m"
```

### Storage
- Redis PVC: 1Gi
- Access Mode: ReadWriteOnce
- Persistent across pod restarts

## Observability

### Logging
- Application logs to stdout/stderr
- Kubernetes collects via container runtime
- View with `kubectl logs` or `docker-compose logs`

### Metrics (Not Implemented)
Could add:
- Prometheus for metrics collection
- Grafana for visualization
- Custom application metrics

### Tracing (Not Implemented)
Could add:
- Jaeger or Zipkin
- OpenTelemetry instrumentation
- Distributed tracing across services

## Configuration Management

### ConfigMaps (Non-Sensitive)
- Service URLs
- Redis connection info
- Application settings

### Secrets (Sensitive)
- API keys
- Secret keys
- Passwords

### Environment Variables
- Pod metadata (name, IP, node)
- Kubernetes downward API
- ConfigMap and Secret references

## Deployment Strategies

### Current: Recreate
- All old pods terminated
- Then new pods created
- Brief downtime during update

### Alternative: Rolling Update
```yaml
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 1
    maxUnavailable: 0
```
- Zero-downtime deployments
- Gradual replacement of pods

### Alternative: Blue/Green
- Deploy new version alongside old
- Switch traffic when ready
- Quick rollback if issues

## Monitoring Commands

### Docker Compose
```bash
# View all containers
docker-compose ps

# Check resource usage
docker stats

# Inspect network
docker network inspect dockerdemo_demo-network

# View logs
docker-compose logs -f service-a
```

### Kubernetes
```bash
# View pods
kubectl get pods -n demo -o wide

# Check services
kubectl get svc -n demo

# View endpoints
kubectl get endpoints -n demo

# Resource usage
kubectl top pods -n demo

# Events
kubectl get events -n demo

# Describe pod
kubectl describe pod <pod-name> -n demo
```

## Extension Ideas

1. **Add API Gateway** (Kong, Ambassador)
2. **Implement Message Queue** (RabbitMQ, Kafka)
3. **Add Monitoring** (Prometheus + Grafana)
4. **Implement Tracing** (Jaeger)
5. **Add Service Mesh** (Istio, Linkerd)
6. **Implement CI/CD** (GitHub Actions, GitLab CI)
7. **Add Database** (PostgreSQL with persistent storage)
8. **Implement Caching** (Redis for application cache)
9. **Add Rate Limiting**
10. **Implement Authentication/Authorization** (JWT, OAuth)

