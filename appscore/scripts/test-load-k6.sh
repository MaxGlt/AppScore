#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/../logs"
K6_DIR="/tmp/k6-tests"

mkdir -p "${LOG_DIR}"
LOG_FILE="${LOG_DIR}/appscore-loadtest-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "${LOG_FILE}")
exec 2> >(tee -a "${LOG_FILE}" >&2)

echo "Tests de Charge k6 - AppScore"
echo "Log: ${LOG_FILE}"
echo "================================"

### 1. Installation k6
echo "[1/4] Installation k6..."
if ! command -v k6 >/dev/null 2>&1; then
  echo "Téléchargement k6..."
  curl -L https://github.com/grafana/k6/releases/download/v0.53.0/k6-v0.53.0-linux-amd64.tar.gz -o /tmp/k6.tar.gz
  tar -xzf /tmp/k6.tar.gz -C /tmp/ k6-v0.53.0-linux-amd64/k6
  sudo mv /tmp/k6-v0.53.0-linux-amd64/k6 /usr/local/bin/
  rm -rf /tmp/k6.tar.gz /tmp/k6-v0.53.0-linux-amd64/
  echo "k6 installé"
else
  echo "k6 déjà installé ($(k6 version))"
fi

### 2. Création scripts k6
echo "[2/4] Création scripts de test..."

mkdir -p "${K6_DIR}"

# Test 1: WEBMVC (Frontend)
cat > "${K6_DIR}/webmvc-test.js" << 'EOF'
import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  insecureSkipTLSVerify: true,
  stages: [
    { duration: '30s', target: 10 },
    { duration: '2m',  target: 10 },
    { duration: '30s', target: 20 },
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    http_req_duration: ['p(95)<800'],
    http_req_failed: ['rate<0.005'],  // < 0.5% erreurs
    http_reqs: ['count>200'],
  },
};

export default function () {
  const params = {
    insecureSkipTLSVerify: true,
  };

  const res = http.get('https://webmvc.appscore.local/', params);

  check(res, {
    'status 200': (r) => r.status === 200,
    'response OK': (r) => r.status >= 200 && r.status < 400,
  });

  sleep(1);
}
EOF

# Test 2: API Backend
cat > "${K6_DIR}/api-test.js" << 'EOF'
import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  insecureSkipTLSVerify: true,
  vus: 15,
  duration: '1m30s',
  thresholds: {
    http_req_duration: ['p(90)<500'],
    http_req_failed: ['rate<0.001'],  // < 0.1% erreurs (valeur numérique correcte)
  },
};

export default function () {
  const API_URL = 'https://api.appscore.local/';

  const res = http.get(API_URL);

  check(res, {
    'API status 200': (r) => r.status === 200,
  });

  sleep(0.5);
}
EOF

# Test 3: Charge Mixte (Global)
cat > "${K6_DIR}/load-global.js" << 'EOF'
import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  insecureSkipTLSVerify: true,
  stages: [
    { duration: '1m', target: 25 },
    { duration: '3m', target: 25 },
    { duration: '1m', target: 50 },  // Pic de charge
    { duration: '1m', target: 0 },
  ],
};

const BASE_URL = 'https://webmvc.appscore.local';

export default function () {
  http.batch([
    ['GET', `${BASE_URL}/`],
    ['GET', `${BASE_URL}/api/status`],
  ]);

  sleep(1);
}
EOF

echo "Scripts créés dans ${K6_DIR}"

### 3. Lancement Tests
echo "[3/4] Lancement tests de charge..."

cd "${K6_DIR}"

# Test 1: WebMVC
echo "Test WEBMVC (10→20 VU, 3m30s)..."
k6 run webmvc-test.js --out "json=${K6_DIR}/webmvc-results.json"

# Test 2: Global
echo ""
echo "Test GLOBAL (25→50 VU, 6m)..."
k6 run load-global.js --out "json=${K6_DIR}/global-results.json"

### 4. Résultats & Rapport
echo "[4/4] RAPPORT FINAL"
echo ""
echo "Fichiers de résultats :"
echo "  WebMVC : cat /tmp/k6-tests/webmvc-results.json"
echo "  Global : cat /tmp/k6-tests/global-results.json"
echo ""
echo "Nettoyage : rm -rf /tmp/k6-tests"
echo "Log complet : ${LOG_FILE}"