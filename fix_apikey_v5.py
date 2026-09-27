#!/usr/bin/env python3
"""Fix apiKey: *** in both provider management screen files."""

def fix_file(filepath, var1, var2):
    """Replace apiKey: *** lines - first occurrence gets var1, second gets var2"""
    with open(filepath, 'r', encoding='utf-8') as f:
        lines = f.readlines()
    
    fixed_lines = []
    count = [0, 0]  # two counters for two different replacements
    
    for line in lines:
        if 'apiKey: ***' in line:
            count[0] += 1
            if count[0] == 1:
                # First occurrence
                new_line = line.replace('apiKey: ***', f'apiKey: {var1},')
            else:
                # Second occurrence
                new_line = line.replace('apiKey: ***', f'apiKey: {var2},')
            fixed_lines.append(new_line)
        else:
            fixed_lines.append(line)
    
    with open(filepath, 'w', encoding='utf-8') as f:
        f.writelines(fixed_lines)
    
    return count[0]

# Fix translation screen
# Line 133: in add method, needs keyCtrl.text.trim()
# Line 371: in update method, needs updatedKey
count1 = fix_file('lib/features/translation/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()', 'updatedKey')
print(f"Translation screen: fixed {count1} occurrences")

# Fix providers screen
# Line 134: in add method, needs keyCtrl.text.trim()
# Line 345: in update method, needs updatedKey
count2 = fix_file('lib/features/providers/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()', 'updatedKey')
print(f"Providers screen: fixed {count2} occurrences")

# Verify
import subprocess
result = subprocess.run(['grep', '-n', 'apiKey:'], 
                       ['lib/features/translation/presentation/screens/provider_management_screen.dart',
                        'lib/features/providers/presentation/screens/provider_management_screen.dart'],
                       capture_output=True, text=True, cwd='/data/data/com.termux/files/home/project-hail-mary')
print("\nVerification:")
print(result.stdout)
