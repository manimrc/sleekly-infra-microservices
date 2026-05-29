# Local Microservices Docker Testing Guide

This guide describes how to run and verify the complete Sleekly microservices setup locally using Docker Compose and the Nginx Gateway.

---

## 🛠️ Prerequisites

Ensure you have the following installed locally:
1. **Docker & Docker Compose** (Docker Desktop recommended)
2. **cURL** or a REST client (e.g., Postman / Thunder Client) for API testing
3. **PostgreSQL Client** (optional, e.g., `psql` or pgAdmin) to inspect the databases

---

## 🚀 1. Booting Up the Stack

All microservices are orchestrated by the compose configuration file located inside the `sleekly-infra/` directory.

1. Navigate to the `sleekly-infra/` directory (or use the `-f` flag pointing to it).
2. Run the Docker Compose up command to build images and run containers:
   ```bash
   docker compose -f sleekly-infra/docker-compose.yml up --build
   ```

This will automatically:
* Spin up the PostgreSQL database (`sleekly-postgres-microservices`).
* Run the respective SQLx migrations for the `auth`, `canvas`, and `journal` microservices.
* Build and launch the three Rust microservices (`auth-service` on `8081`, `canvas-service` on `8082`, `journal-service` on `8083`).
* Build the Next.js frontend (`sleekly-frontend-microservices` on `3000`).
* Launch the Nginx API Ingress Gateway (`sleekly-nginx-gateway` on port `8080`).

---

## 🔍 2. Verifying Health Endpoints

Each microservice implements its own health check database query:

### 2.1 Auth Service Health
```bash
curl http://localhost:8081/api/health
```
**Expected Response:**
```json
{
  "status": "ok",
  "service": "sleekly-auth-service",
  "version": "0.1.0",
  "database": "connected"
}
```

### 2.2 Canvas Service Health
```bash
curl http://localhost:8082/api/health
```
**Expected Response:**
```json
{
  "status": "ok",
  "service": "sleekly-canvas-service",
  "version": "0.1.0",
  "database": "connected"
}
```

### 2.3 Journal Service Health
```bash
curl http://localhost:8083/api/health
```
**Expected Response:**
```json
{
  "status": "ok",
  "service": "sleekly-journal-service",
  "version": "0.1.0",
  "database": "connected"
}
```

---

## 🧪 3. Verification of E2E Flow (Via Nginx Gateway)

The Nginx Gateway routes all requests arriving at `http://localhost:8080` to the correct microservice.

### Step 3.1: Register a New User
```bash
curl -X POST http://localhost:8080/api/auth/register \
  -H "Content-Type: application/json" \
  -d '{"username":"localdev","display_name":"Local Dev","password":"devpassword"}'
```
**Expected Response:**
Saves cookie (`cc_token`) and returns:
```json
{
  "user": {
    "id": "e2c81d86-0797-40fe-a8bf-0722cc7293a9",
    "username": "localdev",
    "displayName": "Local Dev"
  },
  "recoveryCode": "ABCD-1234-EFGH"
}
```

### Step 3.2: Login
```bash
curl -i -X POST http://localhost:8080/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"localdev","password":"devpassword"}'
```
**Expected Response:**
`HTTP/1.1 200 OK` with a `Set-Cookie` header containing `cc_token=[JWT_TOKEN]`.
*Copy the token value from the cookie or authorization header to use in subsequent requests.*

### Step 3.3: Fetch Workspace Tree (Canvas Service)
```bash
curl http://localhost:8080/api/workspace/tree \
  -H "Authorization: Bearer <YOUR_JWT_TOKEN>"
```
**Expected Response:**
```json
{
  "folders": [],
  "boards": []
}
```

### Step 3.4: Submit Journal Entry (Journal Service)
```bash
curl -X PUT http://localhost:8080/api/journal/2026-05-29 \
  -H "Authorization: Bearer <YOUR_JWT_TOKEN>" \
  -H "Content-Type: application/json" \
  -d '{"mood":"joyful","content":"<p>Working on microservices setup!</p>","reflection_answers":[true,true,true,true,true,true]}'
```
**Expected Response:**
```json
{
  "id": "...",
  "userId": "...",
  "entryDate": "2026-05-29",
  "mood": "joyful",
  "moodScore": 8.0,
  "gratefulText": null,
  "content": "<p>Working on microservices setup!</p>",
  "longTermVision": null,
  "tinyWin": null,
  "reflectionAnswers": [true,true,true,true,true,true],
  "tags": [],
  "photoUrls": []
}
```

---

## 🧹 4. Tearing Down the Stack

To stop and remove all containers, networks, and database volumes:
```bash
docker compose -f sleekly-infra/docker-compose.yml down -v
```
*(The `-v` flag removes the PostgreSQL database volume `postgres_data` to ensure a clean database state for the next run).*
