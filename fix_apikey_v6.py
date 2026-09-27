#!/usr/bin/env python3
"""Fix apiKey: *** in both provider management screen files."""

def fix_file(filepath, var1, var2):
    """Replace apiKey: *** lines - first occurrence gets var1, second gets var2"""
    with open(filepath, 'r', encoding='utf-8') as f:
        content = f.read()
    
    # Find and replace all occurrences
    parts = content.split('apiKey: ***')
    
    if len(parts) == 3:  # 2 occurrences found
        # First replacement (add method)
        parts[1] = f'apiKey: {var1},'
        # Second replacement (update method)
        parts[2] = f'apiKey: {var2},' + parts[2][1:]  # keep the newline
        
        fixed_content = ''.join(parts)
        
        with open(filepath, 'w', encoding='utf-8') as f:
            f.write(fixed_content)
        
        return 2
    else:
        print(f"Expected 2 occurrences in {filepath}, found {len(parts)-1}")
        return 0

# Fix translation screen
count1 = fix_file('lib/features/translation/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()', 'updatedKey')
print(f"Translation screen: fixed {count1} occurrences")

# Fix providers screen  
count2 = fix_file('lib/features/providers/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()', 'updatedKey')
print(f"Providers screen: fixed {count2} occurrences")

# Verify
import subprocess
result = subprocess.run(['grep', '-n', 'apiKey:', 
                        'lib/features/translation/presentation/screens/provider_management_screen.dart',
                        'lib/features/providers/presentation/screens/provider_management_screen.dart'],
                       capture_output=True, text=True, cwd='/data/data/com.termux/files/home/project-hail-mary')
print("\nVerification:")
print(result.stdout)
