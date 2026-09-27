#!/usr/bin/env python3
"""Debug: show exact bytes around apiKey: in both files."""
import re

files = [
    'lib/features/translation/presentation/screens/provider_management_screen.dart',
    'lib/features/providers/presentation/screens/provider_management_screen.dart'
]

for filepath in files:
    print(f"\n{'='*60}")
    print(f"File: {filepath}")
    with open(filepath, 'rb') as f:
        data = f.read()
    
    # Find all positions where "apiKey:" appears
    idx = 0
    while True:
        pos = data.find(b'apiKey:', idx)
        if pos == -1:
            break
        chunk = data[pos:pos+50]
        # Show hex dump of the chunk
        hexdump = ' '.join(f'{b:02x}' for b in chunk[:30])
        print(f"  offset {pos}: hex={hexdump}  raw={repr(chunk)}")
        idx = pos + 1
