#!/bin/bash
# Deploy using Docker Compose

set -e

echo "================================"
echo "Docker Compose Deployment"
echo "================================"
echo ""

cd "$(dirname "$0")/.."

# Build images
echo "Building Docker images..."
docker-compose build

echo ""
echo "Starting services..."
docker-compose up -d

echo ""
echo "Waiting for services to be healthy..."
sleep 10

# Check service health
echo "Checking service health..."
docker-compose ps

echo ""
echo "Services are running!"
echo ""
echo "Service URLs:"
echo "  Service A: http://localhost:5000"
echo "  Service B: http://localhost:3001"
echo "  Redis: localhost:6379"
echo ""
echo "View logs with: docker-compose logs -f"
echo "Run tests with: ./scripts/test-docker.sh"
echo "Stop services with: docker-compose down"

