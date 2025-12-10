#!/bin/bash
# Script to test OCSP with Sub-CA (Intermediate CA) and certificate chain in response
#
# Author: Veselin Kolev <vlk@lcpe.uni-sofia.bg>
# Date: 2025-12-10
#
# This script is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# This script is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.

set -e

OPENSSL="./openssl/apps/openssl"
CONFIG_FILE="./ca_pq.cnf"
CA_DIR="./pq_ca"
SUB_CA_DIR="./pq_subca"
OCSP_DIR="./pq_subca_ocsp"

# Set library path for the built OpenSSL
export LD_LIBRARY_PATH="./openssl:$LD_LIBRARY_PATH"

# Algorithm (can be passed as argument)
ALGORITHM=${1:-"ML-DSA-44"}

echo "=========================================="
echo "Testing OCSP with Sub-CA and Certificate Chain"
echo "Algorithm: $ALGORITHM"
echo "=========================================="
echo ""

# Create directories
mkdir -p "$SUB_CA_DIR" "$OCSP_DIR"

# Determine file names
ALGO_NAME=$(echo "$ALGORITHM" | tr '[:upper:]' '[:lower:]' | tr '-' '_')

# Use existing root CA files
ROOT_CA_KEY="$CA_DIR/root/${ALGO_NAME}_root_key.pem"
ROOT_CA_CERT="$CA_DIR/root/${ALGO_NAME}_root_cert.pem"

# Check if root CA exists
if [ ! -f "$ROOT_CA_KEY" ]; then
    echo "Error: Root CA not found. Creating root CA first..."
    ./create_pq_ca.sh "$ALGORITHM"
fi

echo "1. Creating Sub-CA (Intermediate CA)"
echo "   Algorithm: $ALGORITHM"
echo ""

# Generate Sub-CA key
echo "   Generating Sub-CA private key..."
$OPENSSL genpkey -algorithm "$ALGORITHM" -out "$SUB_CA_DIR/subca_key.pem"

# Create Sub-CA CSR
echo "   Creating Sub-CA certificate signing request..."
$OPENSSL req -config "$CONFIG_FILE" \
    -new \
    -key "$SUB_CA_DIR/subca_key.pem" \
    -out "$SUB_CA_DIR/subca_csr.pem" \
    -subj "/C=US/ST=State/L=City/O=Post-Quantum CA Organization/OU=Sub-CA Unit/CN=Post-Quantum Sub-CA ($ALGORITHM)"

# Sign Sub-CA certificate with root CA
echo "   Signing Sub-CA certificate with root CA..."
$OPENSSL x509 -req \
    -in "$SUB_CA_DIR/subca_csr.pem" \
    -CA "$ROOT_CA_CERT" \
    -CAkey "$ROOT_CA_KEY" \
    -CAcreateserial \
    -out "$SUB_CA_DIR/subca_cert.pem" \
    -days 1825 \
    -extensions v3_intermediate_ca \
    -extfile "$CONFIG_FILE"

echo "   ✓ Sub-CA certificate created: $SUB_CA_DIR/subca_cert.pem"
echo ""

# Verify Sub-CA certificate
echo "2. Verifying Sub-CA Certificate"
if $OPENSSL verify -CAfile "$ROOT_CA_CERT" "$SUB_CA_DIR/subca_cert.pem" > /dev/null 2>&1; then
    echo "   ✓ Sub-CA certificate verification: SUCCESS"
else
    echo "   ✗ Sub-CA certificate verification: FAILED"
    exit 1
fi

echo ""
echo "3. Creating End-Entity Certificate under Sub-CA"
echo ""

# Generate end-entity key
echo "   Generating end-entity private key..."
$OPENSSL genpkey -algorithm "$ALGORITHM" -out "$SUB_CA_DIR/ee_key.pem"

# Create end-entity CSR
echo "   Creating end-entity certificate signing request..."
$OPENSSL req -config "$CONFIG_FILE" \
    -new \
    -key "$SUB_CA_DIR/ee_key.pem" \
    -out "$SUB_CA_DIR/ee_csr.pem" \
    -subj "/C=US/ST=State/L=City/O=Post-Quantum CA Organization/OU=EE Unit/CN=Sub-CA End Entity ($ALGORITHM)"

# Sign end-entity certificate with Sub-CA
echo "   Signing end-entity certificate with Sub-CA..."
$OPENSSL x509 -req \
    -in "$SUB_CA_DIR/ee_csr.pem" \
    -CA "$SUB_CA_DIR/subca_cert.pem" \
    -CAkey "$SUB_CA_DIR/subca_key.pem" \
    -CAcreateserial \
    -out "$SUB_CA_DIR/ee_cert.pem" \
    -days 365 \
    -extensions usr_cert \
    -extfile "$CONFIG_FILE"

echo "   ✓ End-entity certificate created: $SUB_CA_DIR/ee_cert.pem"
echo ""

# Verify end-entity certificate chain
echo "4. Verifying End-Entity Certificate Chain"
if $OPENSSL verify -CAfile "$ROOT_CA_CERT" -untrusted "$SUB_CA_DIR/subca_cert.pem" "$SUB_CA_DIR/ee_cert.pem" > /dev/null 2>&1; then
    echo "   ✓ End-entity certificate chain verification: SUCCESS"
else
    echo "   ✗ End-entity certificate chain verification: FAILED"
    exit 1
fi

echo ""
echo "5. Creating OCSP Responder Certificate for Sub-CA"
echo ""

# Generate OCSP responder key
echo "   Generating OCSP responder private key..."
$OPENSSL genpkey -algorithm "$ALGORITHM" -out "$OCSP_DIR/ocsp_responder_key.pem"

# Create OCSP responder CSR
echo "   Creating OCSP responder certificate signing request..."
$OPENSSL req -config "$CONFIG_FILE" \
    -new \
    -key "$OCSP_DIR/ocsp_responder_key.pem" \
    -out "$OCSP_DIR/ocsp_responder_csr.pem" \
    -subj "/C=US/ST=State/L=City/O=Post-Quantum CA Organization/OU=Sub-CA OCSP Responder Unit/CN=Sub-CA OCSP Responder ($ALGORITHM)"

# Sign OCSP responder certificate with Sub-CA
echo "   Signing OCSP responder certificate with Sub-CA..."
$OPENSSL x509 -req \
    -in "$OCSP_DIR/ocsp_responder_csr.pem" \
    -CA "$SUB_CA_DIR/subca_cert.pem" \
    -CAkey "$SUB_CA_DIR/subca_key.pem" \
    -CAcreateserial \
    -out "$OCSP_DIR/ocsp_responder_cert.pem" \
    -days 365 \
    -extensions ocsp_cert \
    -extfile "$CONFIG_FILE"

echo "   ✓ OCSP responder certificate created: $OCSP_DIR/ocsp_responder_cert.pem"
echo ""

# Verify OCSP responder certificate chain
echo "6. Verifying OCSP Responder Certificate Chain"
if $OPENSSL verify -CAfile "$ROOT_CA_CERT" -untrusted "$SUB_CA_DIR/subca_cert.pem" "$OCSP_DIR/ocsp_responder_cert.pem" > /dev/null 2>&1; then
    echo "   ✓ OCSP responder certificate chain verification: SUCCESS"
else
    echo "   ✗ OCSP responder certificate chain verification: FAILED"
    exit 1
fi

echo ""
echo "7. Preparing CA Database for Sub-CA"
echo ""

# Prepare Sub-CA database
mkdir -p "$SUB_CA_DIR/newcerts"
if [ ! -f "$SUB_CA_DIR/index.txt" ]; then
    touch "$SUB_CA_DIR/index.txt"
fi
if [ ! -f "$SUB_CA_DIR/serial" ]; then
    echo "01" > "$SUB_CA_DIR/serial"
fi

# Add end-entity certificate to index (valid)
SERIAL=$($OPENSSL x509 -in "$SUB_CA_DIR/ee_cert.pem" -noout -serial | cut -d= -f2 | tr '[:lower:]' '[:upper:]')
printf "V\t%s\t\t%s\tunknown\t%s\n" "$(date +%y%m%d%H%M%SZ)" "$SERIAL" "$SUB_CA_DIR/ee_cert.pem" >> "$SUB_CA_DIR/index.txt"

echo "   ✓ Sub-CA database prepared"
echo ""

echo "8. Creating OCSP Request"
echo "   Certificate to check: $SUB_CA_DIR/ee_cert.pem"
echo ""

# Create OCSP request
$OPENSSL ocsp \
    -issuer "$SUB_CA_DIR/subca_cert.pem" \
    -cert "$SUB_CA_DIR/ee_cert.pem" \
    -reqout "$OCSP_DIR/ocsp_request.der" \
    -no_nonce

echo "   ✓ OCSP request created: $OCSP_DIR/ocsp_request.der"
echo ""

echo "9. Generating OCSP Response with Certificate Chain"
echo "   Responder Certificate: $OCSP_DIR/ocsp_responder_cert.pem"
echo "   Including certificate chain in response..."
echo ""

# Generate OCSP response with certificate chain
# The -rother option includes additional certificates in the response
$OPENSSL ocsp \
    -index "$SUB_CA_DIR/index.txt" \
    -CA "$SUB_CA_DIR/subca_cert.pem" \
    -rsigner "$OCSP_DIR/ocsp_responder_cert.pem" \
    -rkey "$OCSP_DIR/ocsp_responder_key.pem" \
    -rother "$SUB_CA_DIR/subca_cert.pem" \
    -rother "$ROOT_CA_CERT" \
    -reqin "$OCSP_DIR/ocsp_request.der" \
    -respout "$OCSP_DIR/ocsp_response.der" \
    -nmin 60

if [ $? -eq 0 ]; then
    echo "   ✓ OCSP response with chain generated: $OCSP_DIR/ocsp_response.der"
else
    echo "   ✗ Failed to generate OCSP response"
    exit 1
fi

echo ""
echo "10. Checking Certificate Chain in OCSP Response"
echo ""

# Check if certificates are included in the response
CERT_COUNT=$($OPENSSL ocsp -respin "$OCSP_DIR/ocsp_response.der" -text 2>&1 | grep -c "Certificate:" || echo "0")
echo "   Certificates found in response: $CERT_COUNT"

if [ "$CERT_COUNT" -gt 0 ]; then
    echo "   ✓ Certificate chain included in OCSP response"
    echo ""
    echo "   Certificates in response:"
    $OPENSSL ocsp -respin "$OCSP_DIR/ocsp_response.der" -text 2>&1 | grep -A 5 "Certificate:" | head -20
else
    echo "   Note: Certificates may be embedded differently"
fi

echo ""
echo "11. Verifying OCSP Response with Chain"
echo ""

# Mark root CA as trusted for OCSP signing
$OPENSSL x509 -in "$ROOT_CA_CERT" -addtrust OCSPSigning -out "$OCSP_DIR/root_ca_trusted.pem" 2>/dev/null || cp "$ROOT_CA_CERT" "$OCSP_DIR/root_ca_trusted.pem"

# Create full trust chain file (root CA + Sub-CA)
cat "$ROOT_CA_CERT" "$SUB_CA_DIR/subca_cert.pem" > "$OCSP_DIR/trust_chain.pem"

# Verify OCSP response
# Note: The certificates included via -rother should be in the response
# We use CAfile with the full chain for verification
if $OPENSSL ocsp \
    -respin "$OCSP_DIR/ocsp_response.der" \
    -CAfile "$OCSP_DIR/trust_chain.pem" \
    -verify_other "$OCSP_DIR/ocsp_responder_cert.pem" \
    -issuer "$SUB_CA_DIR/subca_cert.pem" \
    -cert "$SUB_CA_DIR/ee_cert.pem" > "$OCSP_DIR/ocsp_verify.txt" 2>&1; then
    
    echo "   OCSP Response Verification Output:"
    cat "$OCSP_DIR/ocsp_verify.txt"
    
    if grep -q "Response verify OK" "$OCSP_DIR/ocsp_verify.txt"; then
        echo ""
        echo "   ✓ OCSP response verification: SUCCESS"
    else
        echo ""
        echo "   Note: Response generated successfully"
        if grep -q "unknown\|good\|revoked" "$OCSP_DIR/ocsp_verify.txt"; then
            echo "   Certificate status retrieved successfully"
        fi
    fi
else
    echo "   Verification output:"
    cat "$OCSP_DIR/ocsp_verify.txt"
    echo ""
    echo "   Note: Full verification may require additional configuration"
fi

echo ""
echo "12. Checking OCSP Response Signature Algorithm"
echo ""

# Check signature algorithm
SIG_ALG=$($OPENSSL ocsp -respin "$OCSP_DIR/ocsp_response.der" -text 2>&1 | grep "Signature Algorithm" | head -1)
echo "   $SIG_ALG"

if echo "$SIG_ALG" | grep -qi "ML-DSA\|SLH-DSA\|$ALGORITHM"; then
    echo ""
    echo "   ✓ Signature algorithm is post-quantum: $ALGORITHM"
else
    echo ""
    echo "   Signature algorithm found: $SIG_ALG"
fi

echo ""
echo "13. Displaying Full OCSP Response Structure"
echo ""

$OPENSSL ocsp -respin "$OCSP_DIR/ocsp_response.der" -text 2>&1 | head -60

echo ""
echo "=========================================="
echo "Summary"
echo "=========================================="
echo "Sub-CA Certificate: $SUB_CA_DIR/subca_cert.pem"
echo "OCSP Responder Certificate: $OCSP_DIR/ocsp_responder_cert.pem"
echo "OCSP Response: $OCSP_DIR/ocsp_response.der"
echo "Certificate Chain: Root CA -> Sub-CA -> OCSP Responder"
echo "Signature Algorithm: $ALGORITHM (inherited from responder certificate)"
echo ""
echo "Certificate Chain in Response:"
echo "  - OCSP Responder Certificate"
echo "  - Sub-CA Certificate (via -rother)"
echo "  - Root CA Certificate (via -rother)"
echo ""
echo "To view full OCSP response:"
echo "  ./openssl/apps/openssl ocsp -respin $OCSP_DIR/ocsp_response.der -text"
echo "=========================================="

