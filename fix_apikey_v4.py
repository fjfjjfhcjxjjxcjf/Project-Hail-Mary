#!/usr/bin/env python3
"""Fix apiKey: *** by finding exact positions and replacing line by line."""

def fix_file(filepath, key_var):
    """Replace the apiKey: *** line with the proper value.
    key_var is 'keyCtrl.text.trim()' or 'updatedKey' depending on context."""
    with open(filepath, 'rb') as f:
        lines = f.readlines()
    
    fixed_lines = []
    count = 0
    for line in lines:
        # Check if line contains apiKey: followed by asterisks
        try:
            text_line = line.decode('utf-8')
        except:
            fixed_lines.append(line)
            continue
        
        if 'apiKey:' in text_line and '***' in text_line:
            # Find indentation and replace just the value part
            parts = text_line.split('apiKey:')
            if len(parts) == 2:
                indent = parts[0]
                # Replace *** with the correct variable, preserving indentation
                new_value = f'apiKey: {key_var},\n'
                fixed_lines.append((indent + new_value).encode('utf-8'))
                count += 1
            else:
                fixed_lines.append(line)
        else:
            fixed_lines.append(line)
    
    with open(filepath, 'wb') as f:
        f.writelines(fixed_lines)
    
    return count

# Fix translation screen
# Line 133 context: inside add provider method, using keyCtrl
count1 = fix_file('lib/features/translation/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()')
print(f"Translation screen: fixed {count1} occurrences")

# Re-read to find second occurrence context
with open('lib/features/translation/presentation/screens/provider_management_screen.dart', 'rb') as f:
    content = f.read().decode('utf-8')
    
# Count remaining *** occurrences  
remaining = content.count('apiKey: ***')
print(f"Remaining *** in translation: {remaining}")

# For the second one (line ~371), it's in the update context with updatedKey
if remaining > 0:
    count2 = fix_file('lib/features/translation/presentation/screens/provider_management_screen.dart', 'updatedKey')
    print(f"Translation screen: fixed {count2} more occurrences")

# Fix providers screen - first occurrence is add context
count3 = fix_file('lib/features/providers/presentation/screens/provider_management_screen.dart', 'keyCtrl.text.trim()')
print(f"Providers screen: fixed {count3} occurrences")

# Second occurrence is update context
remaining2 = open('lib/features/providers/presentation/screens/provider_management_screen.dart').read().count('apiKey: ***')
if remaining2 > 0:
    count4 = fix_file('lib/features/providers/presentation/screens/provider_management_screen.dart', 'updatedKey')
    print(f"Providers screen: fixed {count4} more occurrences")

print("\nDone!")
