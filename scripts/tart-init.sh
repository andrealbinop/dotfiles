#!/usr/bin/env bash

VM_NAME="${1:-dotfiles-test}"
TART_IMAGE="ghcr.io/cirruslabs/macos-tahoe-base:latest"

# Create VM
if ! tart list | grep -q "^$VM_NAME "; then
  echo "[+] Creating VM $VM_NAME from $TART_IMAGE..."
  tart clone "$TART_IMAGE" "$VM_NAME"
fi

tart run --dir=dotfiles:./ "$VM_NAME"