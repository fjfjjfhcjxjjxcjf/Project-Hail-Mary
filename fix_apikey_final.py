#!/usr/bin/env python3
"""Fix apiKey: *** in both provider management screen files."""

import re

def fix_file(filepath):
    with open(filepath, 'rb') as f:
        data = f.read()
    
    original = data
    
    # Find all "apiKey: ***" with trailing whitespace
    pattern = b'apiKey: \\*\\*'
    matches = list(re.finditer(pattern, data))
    print(f"\n{filepath}: {len(matches)} occurrences found")
    
    # Determine context for each match
    results = []
    for m in matches:
        start = m.start()
        # Get surrounding context
        ctx_start = max(0, start - 200)
        ctx_end = min(len(data), start + 100)
        ctx = data[ctx_start:ctx_end]
        
        if b'updatedProvider' in ctx or b'updatedKey' in ctx:
            replacement = b'apiKey: updatedKey,'
        else:
            replacement = b'apiKey: keyCtrl.text.trim(),'
        
        old_bytes = data[start:start+len(m.group())]
        results.append((start, old_bytes, replacement))
    
    # Apply replacements in reverse order to preserve offsets
    for start, old_bytes, replacement in reversed(results):
        # Replace "apiKey: ***" with replacement (keeping any trailing whitespace)
        suffix = old_bytes[len(b'apiKey: ***'):]
        data = data[:start] + replacement + suffix + data[start + len(old_bytes):]
    
    if data != original:
        with open(filepath, 'wb') as f:
            f.write(data)
        print(f"  Fixed {len(results)} occurrences")
    else:
        print(f"  No changes made")
    
    # Verify
    remaining = data.count(b'apiKey: ***')
    print(f"  Remaining 'apiKey: ***': {remaining}")
    return remaining == 0

files = [
    'lib/features/translation/presentation/screens/provider_management_screen.dart',
    'lib/features/providers/presentation/screens/provider_management_screen.dart'
]

all_ok = True
for f in files:
    if not fix_file(f):
        all_ok = False

print(f"\n{'='*60}")
print(f"All fixes applied successfully!" if all_ok else "Some fixes failed!")
