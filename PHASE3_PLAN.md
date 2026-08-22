# PHASE3_PLAN.md — Translation Pipeline Integration

## Phase 3: Translation Pipeline Integration
### 🎯 Goal
Integrate the TranslationOrchestrator with the UI to provide:
- Real-time translation progress tracking
- Batch translation with chunking
- Error handling and retry logic
- Cancellation support
- Translation history

### 📁 Expected Files
| **File** | **Purpose** |
|----------|-------------|
| `lib/features/translation/domain/services/translation_progress_tracker.dart` | Track translation progress |
| `lib/features/translation/presentation/providers/translation_state_provider.dart` | State management for translations |
| `lib/features/translation/presentation/widgets/translation_progress_widget.dart` | Progress UI widget |
| `lib/features/translation/presentation/screens/translation_history_screen.dart` | History screen |
| `lib/features/translation/domain/entities/translation_progress.dart` | Progress entity |

### 🔗 Dependencies
- `TranslationOrchestrator` (Phase 1)
- `TranslationContextManager` (Phase 1)
- `ProviderRegistry` (Phase 2A)

### ⚠️ Risks
1. **Performance** – Large documents may cause memory issues
2. **Network** – Translation API calls may fail
3. **Cancellation** – Need to handle mid-translation cancellation

### ✅ Acceptance Criteria
- [ ] Progress bar shows percentage
- [ ] Chunk-by-chunk translation visible
- [ ] Error handling with retry option
- [ ] Cancellation stops translation
- [ ] Translation history saved
- [ ] No analyzer errors

### ⚖️ Estimated Complexity
**Medium** (3-5 days)

---

## Phase 3A: Translation Progress Tracker
### 🎯 Goal
Implement real-time progress tracking for translations

### Tasks
1. Create `TranslationProgressTracker` service
2. Add progress events (starting, chunk, complete, error)
3. Integrate with TranslationOrchestrator

### 📁 Expected Files
- `lib/features/translation/domain/services/translation_progress_tracker.dart`
- `lib/features/translation/domain/entities/translation_progress.dart`

---

## Phase 3B: Translation State Management
### 🎯 Goal
Manage translation state with Riverpod

### Tasks
1. Create `TranslationStateNotifier`
2. Add state for: idle, translating, paused, error, completed
3. Handle chunk progress updates

### 📁 Expected Files
- `lib/features/translation/presentation/providers/translation_state_provider.dart`

---

## Phase 3C: Progress UI Widget
### 🎯 Goal
Display translation progress in UI

### Tasks
1. Create `TranslationProgressWidget`
2. Show progress bar with percentage
3. Show current chunk info
4. Show error state with retry button

### 📁 Expected Files
- `lib/features/translation/presentation/widgets/translation_progress_widget.dart`

---

## Phase 3D: Translation History
### 🎯 Goal
Track and display translation history

### Tasks
1. Create `TranslationHistoryService`
2. Save completed translations
3. Display history in UI
4. Allow resuming failed translations

### 📁 Expected Files
- `lib/features/translation/presentation/screens/translation_history_screen.dart`
- `lib/features/translation/domain/services/translation_history_service.dart`

---

## Phase 3E: Integration with TranslationScreen
### 🎯 Goal
Integrate all components into TranslationScreen

### Tasks
1. Update `TranslationScreen` to use new providers
2. Add progress widget to UI
3. Add error handling
4. Add cancellation support

### 📁 Expected Files
- Update `lib/features/translation/presentation/screens/translation_screen.dart`

---

## 📌 Phase 3 Readiness Checklist
- [ ] Phase 1 architecture intact
- [ ] Phase 2 providers working
- [ ] CI/CD pipeline green
- [ ] No breaking changes
- [ ] Documentation updated

### 🚀 Suggested First Task
**Phase 3A: Translation Progress Tracker**
- Create `TranslationProgressTracker` service
- Implement progress events
- Integrate with TranslationOrchestrator
