#!/usr/bin/env python3
import sys

files = [
    'lib/features/translation/presentation/screens/provider_management_screen.dart',
    'lib/features/providers/presentation/screens/provider_management_screen.dart'
]

for filepath in files:
    with open(filepath, 'r') as f:
        lines = f.readlines()

    modified = False
    for i, line in enumerate(lines):
        stripped = line.rstrip('\n')
        if 'apiKey:' in stripped and '***' in stripped:
            # Determine what value to use based on context
            # Look at surrounding lines for context
            context_start = max(0, i - 5)
            context_end = min(len(lines), i + 3)
            context = ''.join(lines[context_start:context_end])

            if 'keyCtrl.text.trim()' in context or 'nameCtrl' in context or 'urlCtrl' in context:
                # This is in the add provider method - use keyCtrl
                new_line = stripped.replace('***', 'keyCtrl.text.trim()')
            elif 'updatedKey' in context:
                # This is in the update method - use updatedKey
                new_line = stripped.replace('***', 'updatedKey')
            else:
                # Default to updatedKey as it's the more common case
                new_line = stripped.replace('***', 'updatedKey')

            print(f"Replacing in {filepath}:{i+1}: {repr(stripped)} -> {repr(new_line)}")
            lines[i] = new_line + '\n'
            modified = True

    if modified:
        with open(filepath, 'w') as f:
            f.writelines(lines)
        print(f"Fixed {filepath}")
    else:
        print(f"No changes needed for {filepath}")

# Verify results
print("\n=== Verification ===")
for filepath in files:
    with open(filepath, 'r') as f:
        content = f.read()
    count = content.count('apiKey: ***')
    print(f"{filepath}: {count} remaining 'apiKey: ***' occurrences")
    if count > 0:
        for i, line in enumerate(content.split('\n'), 1):
            if 'apiKey: ***' in line:
                print(f"  Line {i}: {line.strip()}")
