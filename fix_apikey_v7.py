#!/usr/bin/env python3
"""Fix apiKey: *** using regex on raw bytes."""
import re

def fix_file(filepath, var1, var2):
    with open(filepath, 'rb') as f:
        content = f.read()
    
    # Find all occurrences of "apiKey: ***" followed by newline
    pattern = rb'apiKey:\s+\*\*\*'
    matches = list(re.finditer(pattern, content))
    
    print(f"{filepath}: Found {len(matches)} matches")
    
    if len(matches) == 2:
        # Get positions
        pos1 = matches[0].start()
        pos2 = matches[1].start()
        
        # Extract context to determine which variable to use
        # First match (add method) should use keyCtrl.text.trim()
        # Second match (update method) should use updatedKey
        
        # Replace first occurrence
        before1 = content[:pos1]
        after1 = content[pos1 + len(matches[0].group()):]
        
        # Check what comes after to preserve indentation
        next_line_start = after1.find(b'\n')
        if next_line_start != -1:
            indent = after1[:next_line_start]
        else:
            indent = b''
        
        new_content = before1 + b'apiKey: ' + var1.encode() + b',\n' + indent + after1[next_line_start+1:]
        
        # Now find the second occurrence in new content
        matches2 = list(re.finditer(pattern, new_content))
        if len(matches2) == 1:
            pos2_new = matches2[0].start()
            before2 = new_content[:pos2_new]
            after2 = new_content[pos2_new + len(matches2[0].group()):]
            
            next_line_start2 = after2.find(b'\n')
            if next_line_start2 != -1:
                indent2 = after2[:next_line_start2]
            else:
                indent2 = b''
            
            final_content = before2 + b'apiKey: ' + var2.encode() + b',\n' + indent2 + after2[next_line_start2+1:]
            
            with open(filepath, 'wb') as f:
                f.write(final_content)
            
            print(f"  Fixed both occurrences")
            return 2
    
    return 0

files = [
    ('lib/features/translation/presentation/screens/provider_management_screen.dart', b'keyCtrl.text.trim()', b'updatedKey'),
    ('lib/features/providers/presentation/screens/provider_management_screen.dart', b'keyCtrl.text.trim()', b'updatedKey'),
]

for filepath, var1, var2 in files:
    count = fix_file(filepath, var1, var2)
    if count == 0:
        print(f"  Failed to fix {filepath}")

# Verify
print("\n=== Verification ===")
for filepath in [f[0] for f in files]:
    with open(filepath, 'rb') as f:
        content = f.read()
    remaining = content.count(b'apiKey: ***')
    print(f"{filepath}: {remaining} remaining")
    
    # Show all apiKey lines
    for line in content.decode('utf-8').split('\n'):
        if 'apiKey:' in line:
            print(f"  {line.strip()}")
