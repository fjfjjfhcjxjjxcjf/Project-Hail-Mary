#!/usr/bin/env python3
"""Fix apiKey: *** issues in provider management screen files."""

import os

def fix_file(filepath):
    """Replace apiKey: *** with appropriate values based on context."""
    with open(filepath, 'r', encoding='utf-8') as f:
        lines = f.readlines()

    fixes = []
    for i, line in enumerate(lines):
        if 'apiKey:' in line and '***' in line:
            # Get surrounding context
            start = max(0, i - 10)
            end = min(len(lines), i + 5)
            context = ''.join(lines[start:end])

            # Determine replacement value
            if 'keyCtrl.text.trim()' in context or 'nameCtrl' in context or 'urlCtrl' in context:
                replacement = 'apiKey: keyCtrl.text.trim(),'
            elif 'updatedKey' in context:
                replacement = 'apiKey: updatedKey,'
            else:
                replacement = 'apiKey: keyCtrl.text.trim(),'

            # Apply fix
            new_line = line.replace('apiKey: ***', replacement).replace('apiKey: ***,', replacement)
            if new_line != line:
                fixes.append((i+1, line.rstrip(), new_line.rstrip()))
                lines[i] = new_line

    if fixes:
        with open(filepath, 'w', encoding='utf-8') as f:
            f.writelines(lines)

    return fixes

# Process both files
files = [
    'lib/features/translation/presentation/screens/provider_management_screen.dart',
    'lib/features/providers/presentation/screens/provider_management_screen.dart'
]

all_fixes = []
for filepath in files:
    if os.path.exists(filepath):
        fixes = fix_file(filepath)
        all_fixes.extend([(filepath, *f) for f in fixes])

# Report results
print("=" * 80)
print("FIX RESULTS")
print("=" * 80)
if all_fixes:
    for filepath, line_num, old_line, new_line in all_fixes:
        print(f"\nFile: {filepath}")
        print(f"Line {line_num}:")
        print(f"  OLD: {old_line}")
        print(f"  NEW: {new_line}")
    print(f"\nTotal fixes applied: {len(all_fixes)}")
else:
    print("\nNo fixes needed - all apiKey fields are already correct.")

# Verification
print("\n" + "=" * 80)
print("VERIFICATION")
print("=" * 80)
for filepath in files:
    with open(filepath, 'r', encoding='utf-8') as f:
        content = f.read()
    remaining = content.count('apiKey: ***')
    print(f"\n{filepath}:")
    print(f"  Remaining 'apiKey: ***' occurrences: {remaining}")
    if remaining == 0:
        # Show all apiKey references
        for i, line in enumerate(content.split('\n'), 1):
            if 'apiKey:' in line:
                print(f"  Line {i}: {line.strip()}")
