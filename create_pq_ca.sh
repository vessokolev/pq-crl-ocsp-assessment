#!/bin/bash
# Script to create CA certificates using NIST Post-Quantum Digital Signature Algorithms
# Supports ML-DSA and SLH-DSA algorithms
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
ROOT_CA_DIR="$CA_DIR/root"
INTERMEDIATE_CA_DIR="$CA_DIR/intermediate"
EE_CERT_DIR="$CA_DIR/end_entity"

# Set library path for the built OpenSSL
export LD_LIBRARY_PATH="./openssl:$LD_LIBRARY_PATH"

# Algorithm to use (can be passed as argument)
ALGORITHM=${1:-"ML-DSA-44"}

echo "=========================================="
echo "Creating Post-Quantum CA Certificate"
echo "Algorithm: $ALGORITHM"
echo "=========================================="
echo ""

# Create directory structure
mkdir -p "$ROOT_CA_DIR"
mkdir -p "$INTERMEDIATE_CA_DIR"
mkdir -p "$EE_CERT_DIR"

# Function to create a self-signed CA certificate
create_root_ca() {
    local algo=$1
    local name=$2
    
    echo "1. Creating Root CA with $algo"
    echo "   Generating private key..."
    $OPENSSL genpkey -algorithm "$algo" -out "$ROOT_CA_DIR/${name}_root_key.pem"
    
    echo "   Creating self-signed CA certificate..."
    $OPENSSL req -config "$CONFIG_FILE" \
        -x509 \
        -new \
        -key "$ROOT_CA_DIR/${name}_root_key.pem" \
        -out "$ROOT_CA_DIR/${name}_root_cert.pem" \
        -days 3650 \
        -extensions v3_ca \
        -subj "/C=US/ST=State/L=City/O=Post-Quantum CA Organization/OU=Post-Quantum CA Unit/CN=Post-Quantum Root CA ($algo)"
    
    echo "   ✓ Root CA certificate created: $ROOT_CA_DIR/${name}_root_cert.pem"
    echo ""
}

# Function to create an intermediate CA certificate
create_intermediate_ca() {
    local algo=$1
    local name=$2
    
    echo "2. Creating Intermediate CA with $algo"
    echo "   Generating private key..."
    $OPENSSL genpkey -algorithm "$algo" -out "$INTERMEDIATE_CA_DIR/${name}_intermediate_key.pem"
    
    echo "   Creating certificate signing request..."
    $OPENSSL req -config "$CONFIG_FILE" \
        -new \
        -key "$INTERMEDIATE_CA_DIR/${name}_intermediate_key.pem" \
        -out "$INTERMEDIATE_CA_DIR/${name}_intermediate_csr.pem" \
        -subj "/C=US/ST=State/L=City/O=Post-Quantum CA Organization/OU=Post-Quantum Intermediate CA Unit/CN=Post-Quantum Intermediate CA ($algo)"
    
    echo "   Signing intermediate CA certificate with root CA..."
    $OPENSSL x509 -req \
        -in "$INTERMEDIATE_CA_DIR/${name}_intermediate_csr.pem" \
        -CA "$ROOT_CA_DIR/${name}_root_cert.pem" \
        -CAkey "$ROOT_CA_DIR/${name}_root_key.pem" \
        -CAcreateserial \
        -out "$INTERMEDIATE_CA_DIR/${name}_intermediate_cert.pem" \
        -days 1825 \
        -extensions v3_intermediate_ca \
        -extfile "$CONFIG_FILE"
    
    echo "   ✓ Intermediate CA certificate created: $INTERMEDIATE_CA_DIR/${name}_intermediate_cert.pem"
    echo ""
}

# Function to create an end-entity certificate
create_end_entity_cert() {
    local algo=$1
    local name=$2
    local cn=$3
    
    echo "3. Creating End-Entity Certificate with $algo"
    echo "   Generating private key..."
    $OPENSSL genpkey -algorithm "$algo" -out "$EE_CERT_DIR/${name}_ee_key.pem"
    
    echo "   Creating certificate signing request..."
    $OPENSSL req -config "$CONFIG_FILE" \
        -new \
        -key "$EE_CERT_DIR/${name}_ee_key.pem" \
        -out "$EE_CERT_DIR/${name}_ee_csr.pem" \
        -subj "/C=US/ST=State/L=City/O=Post-Quantum CA Organization/OU=Post-Quantum EE Unit/CN=$cn"
    
    echo "   Signing end-entity certificate with intermediate CA..."
    $OPENSSL x509 -req \
        -in "$EE_CERT_DIR/${name}_ee_csr.pem" \
        -CA "$INTERMEDIATE_CA_DIR/${name}_intermediate_cert.pem" \
        -CAkey "$INTERMEDIATE_CA_DIR/${name}_intermediate_key.pem" \
        -CAcreateserial \
        -out "$EE_CERT_DIR/${name}_ee_cert.pem" \
        -days 365 \
        -extensions usr_cert \
        -extfile "$CONFIG_FILE"
    
    echo "   ✓ End-entity certificate created: $EE_CERT_DIR/${name}_ee_cert.pem"
    echo ""
}

# Function to display certificate information
show_cert_info() {
    local cert_file=$1
    local title=$2
    
    echo "=========================================="
    echo "$title"
    echo "=========================================="
    $OPENSSL x509 -in "$cert_file" -text -noout | head -30
    echo ""
}

# Main execution
ALGO_NAME=$(echo "$ALGORITHM" | tr '[:upper:]' '[:lower:]' | tr '-' '_')

create_root_ca "$ALGORITHM" "$ALGO_NAME"
create_intermediate_ca "$ALGORITHM" "$ALGO_NAME"
create_end_entity_cert "$ALGORITHM" "$ALGO_NAME" "Post-Quantum Server ($ALGORITHM)"

# Display certificate information
show_cert_info "$ROOT_CA_DIR/${ALGO_NAME}_root_cert.pem" "Root CA Certificate Information"
show_cert_info "$INTERMEDIATE_CA_DIR/${ALGO_NAME}_intermediate_cert.pem" "Intermediate CA Certificate Information"
show_cert_info "$EE_CERT_DIR/${ALGO_NAME}_ee_cert.pem" "End-Entity Certificate Information"

# Verify certificate chain
echo "=========================================="
echo "Verifying Certificate Chain"
echo "=========================================="
echo "Verifying intermediate CA against root CA..."
$OPENSSL verify -CAfile "$ROOT_CA_DIR/${ALGO_NAME}_root_cert.pem" \
    "$INTERMEDIATE_CA_DIR/${ALGO_NAME}_intermediate_cert.pem"

echo ""
echo "Verifying end-entity certificate against CA chain..."
$OPENSSL verify -CAfile "$ROOT_CA_DIR/${ALGO_NAME}_root_cert.pem" \
    -untrusted "$INTERMEDIATE_CA_DIR/${ALGO_NAME}_intermediate_cert.pem" \
    "$EE_CERT_DIR/${ALGO_NAME}_ee_cert.pem"

echo ""
echo "=========================================="
echo "Summary"
echo "=========================================="
echo "Root CA:        $ROOT_CA_DIR/${ALGO_NAME}_root_cert.pem"
echo "Intermediate CA: $INTERMEDIATE_CA_DIR/${ALGO_NAME}_intermediate_cert.pem"
echo "End-Entity Cert: $EE_CERT_DIR/${ALGO_NAME}_ee_cert.pem"
echo ""
echo "To create CA certificates with other algorithms, run:"
echo "  ./create_pq_ca.sh ML-DSA-65"
echo "  ./create_pq_ca.sh ML-DSA-87"
echo "  ./create_pq_ca.sh SLH-DSA-SHA2-128s"
echo "  ./create_pq_ca.sh SLH-DSA-SHA2-256f"
echo "=========================================="

