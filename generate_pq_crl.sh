#!/bin/bash
# Script to generate Certificate Revocation Lists (CRL) signed with Post-Quantum algorithms
# The CRL will be signed using the CA's post-quantum private key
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
CRL_DIR="$CA_DIR/crl"

# Set library path for the built OpenSSL
export LD_LIBRARY_PATH="./openssl:$LD_LIBRARY_PATH"

# Algorithm and CA type (can be passed as arguments)
ALGORITHM=${1:-"ML-DSA-44"}
CA_TYPE=${2:-"root"}  # root or intermediate

echo "=========================================="
echo "Generating Post-Quantum CRL"
echo "Algorithm: $ALGORITHM"
echo "CA Type: $CA_TYPE"
echo "=========================================="
echo ""

# Create CRL directory if it doesn't exist
mkdir -p "$CRL_DIR"

# Determine file names based on algorithm and CA type
ALGO_NAME=$(echo "$ALGORITHM" | tr '[:upper:]' '[:lower:]' | tr '-' '_')

if [ "$CA_TYPE" = "root" ]; then
    CA_KEY="$CA_DIR/root/${ALGO_NAME}_root_key.pem"
    CA_CERT="$CA_DIR/root/${ALGO_NAME}_root_cert.pem"
    CRL_FILE="$CRL_DIR/${ALGO_NAME}_root_crl.pem"
    CA_NAME="Root CA"
elif [ "$CA_TYPE" = "intermediate" ]; then
    CA_KEY="$CA_DIR/intermediate/${ALGO_NAME}_intermediate_key.pem"
    CA_CERT="$CA_DIR/intermediate/${ALGO_NAME}_intermediate_cert.pem"
    CRL_FILE="$CRL_DIR/${ALGO_NAME}_intermediate_crl.pem"
    CA_NAME="Intermediate CA"
else
    echo "Error: CA_TYPE must be 'root' or 'intermediate'"
    exit 1
fi

# Check if CA files exist
if [ ! -f "$CA_KEY" ]; then
    echo "Error: CA private key not found: $CA_KEY"
    echo "Please create the CA certificate first using: ./create_pq_ca.sh $ALGORITHM"
    exit 1
fi

if [ ! -f "$CA_CERT" ]; then
    echo "Error: CA certificate not found: $CA_CERT"
    echo "Please create the CA certificate first using: ./create_pq_ca.sh $ALGORITHM"
    exit 1
fi

# Ensure CA database structure exists
mkdir -p "$CA_DIR/newcerts"
mkdir -p "$CA_DIR/private"
if [ ! -f "$CA_DIR/index.txt" ]; then
    touch "$CA_DIR/index.txt"
fi
if [ ! -f "$CA_DIR/serial" ]; then
    echo "01" > "$CA_DIR/serial"
fi
if [ ! -f "$CA_DIR/crlnumber" ]; then
    echo "01" > "$CA_DIR/crlnumber"
fi

echo "1. Generating CRL signed with $ALGORITHM"
echo "   CA: $CA_NAME"
echo "   CA Certificate: $CA_CERT"
echo "   CA Private Key: $CA_KEY"
echo ""

# Generate CRL
$OPENSSL ca -gencrl \
    -keyfile "$CA_KEY" \
    -cert "$CA_CERT" \
    -out "$CRL_FILE" \
    -config "$CONFIG_FILE" \
    -crldays 30

if [ $? -eq 0 ]; then
    echo "   ✓ CRL generated successfully: $CRL_FILE"
else
    echo "   ✗ Failed to generate CRL"
    exit 1
fi

echo ""
echo "2. Verifying CRL signature..."
if $OPENSSL crl -in "$CRL_FILE" -verify -CAfile "$CA_CERT" > /dev/null 2>&1; then
    echo "   ✓ CRL signature verification: SUCCESS"
else
    echo "   ✗ CRL signature verification: FAILED"
    exit 1
fi

echo ""
echo "3. CRL Information:"
echo "=========================================="
$OPENSSL crl -in "$CRL_FILE" -text -noout | head -20

echo ""
echo "4. Checking Signature Algorithm:"
SIG_ALG=$($OPENSSL crl -in "$CRL_FILE" -text -noout | grep "Signature Algorithm" | head -1)
echo "   $SIG_ALG"

if echo "$SIG_ALG" | grep -q "$ALGORITHM"; then
    echo "   ✓ Signature algorithm matches: $ALGORITHM"
else
    echo "   ✗ Signature algorithm mismatch!"
    exit 1
fi

echo ""
echo "=========================================="
echo "Summary"
echo "=========================================="
echo "CRL File: $CRL_FILE"
echo "Signed by: $CA_NAME ($ALGORITHM)"
echo "Signature Algorithm: $ALGORITHM"
echo ""
echo "To view full CRL details:"
echo "  ./openssl/apps/openssl crl -in $CRL_FILE -text -noout"
echo ""
echo "To verify CRL:"
echo "  ./openssl/apps/openssl crl -in $CRL_FILE -verify -CAfile $CA_CERT"
echo "=========================================="

