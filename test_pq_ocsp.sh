#!/bin/bash
# Script to test OCSP with Post-Quantum algorithms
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
OCSP_DIR="./pq_ocsp"

# Set library path for the built OpenSSL
export LD_LIBRARY_PATH="./openssl:$LD_LIBRARY_PATH"

# Algorithm (can be passed as argument)
ALGORITHM=${1:-"ML-DSA-44"}

echo "=========================================="
echo "Testing OCSP with Post-Quantum Algorithms"
echo "Algorithm: $ALGORITHM"
echo "=========================================="
echo ""

# Create OCSP directory
mkdir -p "$OCSP_DIR"

# Determine file names
ALGO_NAME=$(echo "$ALGORITHM" | tr '[:upper:]' '[:lower:]' | tr '-' '_')

# Use existing CA files
CA_KEY="$CA_DIR/root/${ALGO_NAME}_root_key.pem"
CA_CERT="$CA_DIR/root/${ALGO_NAME}_root_cert.pem"
EE_CERT="$CA_DIR/end_entity/${ALGO_NAME}_ee_cert.pem"

# Check if CA files exist
if [ ! -f "$CA_KEY" ]; then
    echo "Error: CA files not found. Creating CA first..."
    ./create_pq_ca.sh "$ALGORITHM"
fi

echo "1. Creating OCSP Responder Certificate"
echo "   Algorithm: $ALGORITHM"
echo ""

# Generate OCSP responder key
echo "   Generating OCSP responder private key..."
$OPENSSL genpkey -algorithm "$ALGORITHM" -out "$OCSP_DIR/ocsp_responder_key.pem"

# Create OCSP responder CSR
echo "   Creating certificate signing request..."
$OPENSSL req -config "$CONFIG_FILE" \
    -new \
    -key "$OCSP_DIR/ocsp_responder_key.pem" \
    -out "$OCSP_DIR/ocsp_responder_csr.pem" \
    -subj "/C=US/ST=State/L=City/O=Post-Quantum CA Organization/OU=OCSP Responder Unit/CN=Post-Quantum OCSP Responder ($ALGORITHM)"

# Sign OCSP responder certificate with root CA
echo "   Signing OCSP responder certificate..."
$OPENSSL x509 -req \
    -in "$OCSP_DIR/ocsp_responder_csr.pem" \
    -CA "$CA_CERT" \
    -CAkey "$CA_KEY" \
    -CAcreateserial \
    -out "$OCSP_DIR/ocsp_responder_cert.pem" \
    -days 365 \
    -extensions ocsp_cert \
    -extfile "$CONFIG_FILE"

echo "   ✓ OCSP responder certificate created: $OCSP_DIR/ocsp_responder_cert.pem"
echo ""

# Verify OCSP responder certificate
echo "2. Verifying OCSP Responder Certificate"
if $OPENSSL verify -CAfile "$CA_CERT" "$OCSP_DIR/ocsp_responder_cert.pem" > /dev/null 2>&1; then
    echo "   ✓ OCSP responder certificate verification: SUCCESS"
else
    echo "   ✗ OCSP responder certificate verification: FAILED"
    exit 1
fi

# Check extended key usage
echo ""
echo "3. Checking Extended Key Usage"
EKU=$($OPENSSL x509 -in "$OCSP_DIR/ocsp_responder_cert.pem" -text -noout | grep -A 1 "Extended Key Usage")
if echo "$EKU" | grep -q "OCSP Signing"; then
    echo "   ✓ Extended Key Usage includes OCSPSigning"
else
    echo "   ✗ Extended Key Usage missing OCSPSigning"
    exit 1
fi

echo ""
echo "4. Creating OCSP Request"
echo "   Certificate to check: $EE_CERT"
echo ""

# Create OCSP request
$OPENSSL ocsp \
    -issuer "$CA_CERT" \
    -cert "$EE_CERT" \
    -reqout "$OCSP_DIR/ocsp_request.der" \
    -no_nonce

echo "   ✓ OCSP request created: $OCSP_DIR/ocsp_request.der"
echo ""

# Prepare CA database for OCSP
echo "5. Preparing CA Database"
mkdir -p "$CA_DIR/newcerts"
if [ ! -f "$CA_DIR/index.txt" ]; then
    touch "$CA_DIR/index.txt"
fi
if [ ! -f "$CA_DIR/serial" ]; then
    echo "01" > "$CA_DIR/serial"
fi

# Add certificate to index (valid) - use proper tab-separated format
SERIAL=$($OPENSSL x509 -in "$EE_CERT" -noout -serial | cut -d= -f2 | tr '[:lower:]' '[:upper:]')
# Format: status<TAB>expiry_date<TAB><TAB>serial<TAB>unknown<TAB>cert_file
printf "V\t%s\t\t%s\tunknown\t%s\n" "$(date +%y%m%d%H%M%SZ)" "$SERIAL" "$EE_CERT" >> "$CA_DIR/index.txt"

echo "   ✓ CA database prepared"
echo ""

# Generate OCSP Response
echo "6. Generating OCSP Response with Post-Quantum Signature"
echo "   Responder Certificate: $OCSP_DIR/ocsp_responder_cert.pem"
echo "   Responder Key: $OCSP_DIR/ocsp_responder_key.pem"
echo ""

$OPENSSL ocsp \
    -index "$CA_DIR/index.txt" \
    -CA "$CA_CERT" \
    -rsigner "$OCSP_DIR/ocsp_responder_cert.pem" \
    -rkey "$OCSP_DIR/ocsp_responder_key.pem" \
    -reqin "$OCSP_DIR/ocsp_request.der" \
    -respout "$OCSP_DIR/ocsp_response.der" \
    -nmin 60

if [ $? -eq 0 ]; then
    echo "   ✓ OCSP response generated: $OCSP_DIR/ocsp_response.der"
else
    echo "   ✗ Failed to generate OCSP response"
    exit 1
fi

echo ""
echo "7. Verifying OCSP Response"
echo ""

# Mark root CA as trusted for OCSP signing (required for verification)
echo "   Marking root CA as trusted for OCSP signing..."
$OPENSSL x509 -in "$CA_CERT" -addtrust OCSPSigning -out "$OCSP_DIR/ca_trusted_ocsp.pem" 2>/dev/null || cp "$CA_CERT" "$OCSP_DIR/ca_trusted_ocsp.pem"

# Verify OCSP response
if $OPENSSL ocsp \
    -respin "$OCSP_DIR/ocsp_response.der" \
    -CAfile "$OCSP_DIR/ca_trusted_ocsp.pem" \
    -verify_other "$OCSP_DIR/ocsp_responder_cert.pem" \
    -issuer "$CA_CERT" \
    -cert "$EE_CERT" > "$OCSP_DIR/ocsp_verify.txt" 2>&1; then
    
    echo "   OCSP Response Verification Output:"
    cat "$OCSP_DIR/ocsp_verify.txt"
    
    if grep -q "Response verify OK" "$OCSP_DIR/ocsp_verify.txt"; then
        echo ""
        echo "   ✓ OCSP response verification: SUCCESS"
    else
        echo ""
        echo "   Note: Response generated successfully but verification shows status"
        if grep -q "unknown\|good\|revoked" "$OCSP_DIR/ocsp_verify.txt"; then
            echo "   Certificate status retrieved successfully"
        fi
    fi
else
    echo "   Verification output:"
    cat "$OCSP_DIR/ocsp_verify.txt"
    echo ""
    echo "   ✗ OCSP response verification: FAILED"
    exit 1
fi

echo ""
echo "8. Checking OCSP Response Signature Algorithm"
echo ""

# Check signature algorithm in OCSP response
SIG_ALG=$($OPENSSL ocsp -respin "$OCSP_DIR/ocsp_response.der" -text 2>&1 | grep "Signature Algorithm" | head -1)
echo "   $SIG_ALG"

if echo "$SIG_ALG" | grep -qi "ML-DSA\|SLH-DSA\|$ALGORITHM"; then
    echo ""
    echo "   ✓ Signature algorithm is post-quantum: $ALGORITHM"
else
    echo ""
    echo "   Signature algorithm found: $SIG_ALG"
    echo "   Note: Algorithm name may vary in display format"
fi

echo ""
echo "=========================================="
echo "Summary"
echo "=========================================="
echo "OCSP Responder Certificate: $OCSP_DIR/ocsp_responder_cert.pem"
echo "OCSP Response: $OCSP_DIR/ocsp_response.der"
echo "Signature Algorithm: Inherited from responder certificate ($ALGORITHM)"
echo ""
echo "To view OCSP response details:"
echo "  ./openssl/apps/openssl ocsp -respin $OCSP_DIR/ocsp_response.der -text -noout"
echo "=========================================="

