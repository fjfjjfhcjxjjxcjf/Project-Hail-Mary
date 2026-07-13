Widget build(BuildContext context, WidgetRef ref) {
  final customProviders = ref
      .watch(providersProvider)
      .where((p) => p.type == ProviderType.custom)
      .toList();
  final colorScheme = Theme.of(context).colorScheme;

  return Scaffold(
    appBar: AppBar(
      title: const Text('Custom Providers'),
      actions: [
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: () => _showAddProviderSheet(context, ref),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Add or configure custom API providers',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: customProviders.isEmpty
              ? Center(
                  child: Text(
                    'No custom providers added yet',
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                )
              : ListView.builder(
                  itemCount: customProviders.length,
                  itemBuilder: (ctx, idx) {
                    final provider = customProviders[idx];
                    return _ProviderCard(providerId: provider.id);
                  },
                ),
        ),
      ],
    ),
  );
}

void _showAddProviderSheet(BuildContext context, WidgetRef ref) {
  final stopwatch = Stopwatch()..start();
  print('[ProviderManagementScreen] Opening Add Provider dialog');

  final nameCtrl = TextEditingController();
  final urlCtrl = TextEditingController();
  final keyCtrl = TextEditingController();
  final modelCtrl = TextEditingController();
  final tempCtrl = TextEditingController(text: '0.7');
  final maxTokensCtrl = TextEditingController(text: '4096');
  final timeoutCtrl = TextEditingController(text: '60');
  final endpointCtrl = TextEditingController();
  final customModelCtrl = TextEditingController();
  final headersCtrl = TextEditingController(text: '{}');
  ProviderType selectedType = ProviderType.custom;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      print(
        '[ProviderManagementScreen] Add Provider dialog built in ${stopwatch.elapsedMilliseconds}ms',
      );
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              24,
              24,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Add Custom Provider',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Provider Name',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ProviderType>(
                    value: selectedType,
                    items: ProviderType.values
                        .map(
                          (t) =>
                              DropdownMenuItem(value: t, child: Text(t.name)),
                        )
                        .toList(),
                    onChanged: (v) =>
                        setSheetState(() => selectedType = v ?? selectedType),
                    decoration: const InputDecoration(labelText: 'Type'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Base URL',
                      hintText: 'https://api.example.com/v1',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: keyCtrl,
                    decoration: const InputDecoration(labelText: 'API Key'),
                    obscureText: true,
                  ),
                  const SizedBox(height: 12),
                  // Model: dropdown OR custom
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: modelCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Model ID (dropdown)',
                            hintText: 'gpt-4o-mini',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => setSheetState(() {
                          modelCtrl.text = '';
                          customModelCtrl.text = '';
                        }),
                        child: const Text('OR'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: customModelCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Custom Model Name',
                            hintText: 'anthropic/claude-sonnet-4',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Advanced settings
                  ExpansionTile(
                    title: const Text(
                      'Advanced Settings',
                      style: TextStyle(fontSize: 14),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: TextField(
                          controller: tempCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Temperature',
                            hintText: '0.0–2.0',
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: TextField(
                          controller: maxTokensCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Max Tokens',
                            hintText: '1–32768',
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: TextField(
                          controller: timeoutCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Timeout (seconds)',
                            hintText: '10–300',
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: TextField(
                          controller: endpointCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Endpoint Override',
                            hintText: 'https://my-gateway.example.com/v1',
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: TextField(
                          controller: headersCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Headers (JSON)',
                            hintText: '{"Authorization": "Bearer ..."}',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (nameCtrl.text.isEmpty || urlCtrl.text.isEmpty)
                          return;

                        // Validate URL format
                        try {
                          final uri = Uri.parse(urlCtrl.text);
                          if (!uri.hasScheme || !uri.hasAuthority) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Invalid URL: must include scheme (https://) and domain',
                                ),
                              ),
                            );
                            return;
                          }
                        } catch (_) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Invalid URL format')),
                          );
                          return;
                        }

                        final selectedModel = customModelCtrl.text.isNotEmpty
                            ? customModelCtrl.text
                            : modelCtrl.text;
                        final newProvider = AiProvider(
                          id: '',
                          name: nameCtrl.text,
                          type: selectedType,
                          baseUrl: urlCtrl.text,
                          models: modelCtrl.text.isNotEmpty
                              ? [modelCtrl.text]
                              : [],
                          selectedModel: selectedModel,
                          temperature: double.tryParse(tempCtrl.text) ?? 0.7,
                          maxTokens: int.tryParse(maxTokensCtrl.text) ?? 4096,
                          timeoutSeconds: int.tryParse(timeoutCtrl.text) ?? 60,
                          headers: _parseHeaders(headersCtrl.text),
                          endpointOverride: endpointCtrl.text,
                          customModelName: customModelCtrl.text,
                        );
                        // Apply credential via JSON round-trip
                        final json = newProvider.toJson();
                        json['apiKey'] = keyCtrl.text;
                        ref
                            .read(providersProvider.notifier)
                            .add(AiProvider.fromJson(json));
                        Navigator.pop(ctx);
                      },
                      child: const Text('Add Provider'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

Map<String, String> _parseHeaders(String text) {
  try {
    final map = jsonDecode(text) as Map<String, dynamic>? ?? {};
    return map.map((k, v) => MapEntry(k, v.toString()));
  } catch (_) {
    return {};
  }
}

IconData _iconForType(ProviderType type) {
  switch (type) {
    case ProviderType.openai:
      return Icons.auto_awesome;
    case ProviderType.gemini:
      return Icons.diamond;
    case ProviderType.openrouter:
      return Icons.hub;
    case ProviderType.googleAI:
      return Icons.cloud;
    case ProviderType.deepseek:
      return Icons.psychology;
    case ProviderType.claude:
      return Icons.smart_toy;
    case ProviderType.ollama:
    case ProviderType.lmStudio:
      return Icons.computer;
    case ProviderType.custom:
      return Icons.extension;
  }
}
