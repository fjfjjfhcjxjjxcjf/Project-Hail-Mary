
  /// Shows options for exporting the translated document.
  void _showExportOptions() {
    final currentJob = ref.read(translationJobProvider.notifier).currentJob;
    if (currentJob == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.5,
        minChildSize: 0.3,
        maxChildSize: 0.7,
        expand: false,
        builder: (ctx, scrollController) => Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Export Translation', style: Theme.of(context).textTheme.titleLarge),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const Divider(),
              // Export Format Selection
              const Text('Export Format:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8.0, // gap between adjacent chips
                runSpacing: 4.0, // gap between lines
                children: [
                  ChoiceChip(label: const Text('TXT'), selected: true, onSelected: (selected) { /* TODO: Implement TXT export */ }),
                  ChoiceChip(label: const Text('PDF'), selected: false, onSelected: (selected) { /* TODO: Implement PDF export */ }),
                  ChoiceChip(label: const Text('EPUB'), selected: false, onSelected: (selected) { /* TODO: Implement EPUB export */ }),
                  ChoiceChip(label: const Text('DOCX'), selected: false, onSelected: (selected) { /* TODO: Implement DOCX export */ }),
                ],
              ),
              const SizedBox(height: 20),
              // Text Direction Selection
              const Text('Text Direction:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilterChip(avatar: const Icon(Icons.text_rotation_none), label: const Text('LTR'), selected: true, onSelected: (selected) { /* TODO: Set LTR */ }),
                  const SizedBox(width: 10),
                  FilterChip(avatar: const Icon(Icons.text_rotation_down), label: const Text('RTL'), selected: false, onSelected: (selected) { /* TODO: Set RTL */ }),
                ],
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: () {
                  // TODO: Implement export logic based on selections
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Export functionality not yet implemented')));
                },
                child: const Text('Export'),
              ),
            ],
          ),
        ),
      ),
    );
  }