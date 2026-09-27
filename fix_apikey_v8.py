#!/usr/bin/env python3
"""Fix apiKey: *** using line-by-line processing."""

def fix_file(filepath, var1, var2):
    """Replace apiKey: *** lines one by one."""
    with open(filepath, 'r', encoding='utf-8') as f:
        lines = f.readlines()
    
    fixed_lines = []
    count = 0
    
    for line in lines:
        stripped = line.rstrip('\n')
        if 'apiKey:' in stripped and '***' in stripped:
            count += 1
            # Determine which variable to use based on context
            if count == 1:
                new_line = stripped.replace('apiKey: ***', f'apiKey: {var1},') + '\n'
            else:
                new_line = stripped.replace('apiKey: ***', f'apiKey: {var2},') + '\n'
            fixed_lines.append(new_line)
            print(f"Fixed line {len(fixed_lines)}: {stripped} -> {new_line.rstrip()}")
        else:
            fixed_lines.append(line)
    
    with open(filepath, 'w', encoding='utf-8') as f:
        f.writelines(fixed_lines)
    
    return count

files = [
    ('lib/features/translation/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()', 'updatedKey'),
    ('lib/features/providers/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()', 'updatedKey'),
]

for filepath, var1, var2 in files:
    print(f"\nFixing {filepath.split('/')[-1]}...")
    count = fix_file(filepath, var1, var2)
    print(f"Fixed {count} occurrences")

print("\n=== Verification ===")
for filepath in [f[0] for f in files]:
    with open(filepath, 'r', encoding='utf-8') as f:
        content = f.read()
    remaining = content.count('apiKey: ***')
    print(f"{filepath.split('/')[-1]}: {remaining} remaining 'apiKey: ***'")
    for i, line in enumerate(content.split('\n'), 1):
        if 'apiKey:' in line and '***' not in line:
            print(f"  Line {i}: {line.strip()}")
