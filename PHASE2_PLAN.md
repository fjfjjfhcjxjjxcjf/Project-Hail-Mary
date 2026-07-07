# Phase 2: Provider Ecosystem Expansion
## Roadmap

### 🎯 Goal
Transform DocLingo from a static provider system into a **dynamic, community-driven provider ecosystem** with automatic discovery, health checking, and ranking.

---

## Phase 2A: Provider Registry
### 🎯 Goal
Create a **clean, extensible provider registry** that supports:
- Official providers
- Custom providers
- Self-hosted providers
- Future community providers

### 📁 Expected Files
| **File** | **Purpose** |
|----------|-------------|
| `lib/features/providers/domain/entities/provider_registry.dart` | Registry model and logic |
| `lib/features/providers/domain/services/provider_registry_service.dart` | Registry operations (add, remove, update, validate) |
| `lib/features/providers/data/sources/provider_registry_data_source.dart` | Persistence (Hive/JSON) |
| `lib/features/providers/presentation/providers/provider_registry_provider.dart` | Riverpod state management |
| `lib/features/providers/presentation/screens/provider_registry_screen.dart` | UI for registry management |

### 🔗 Dependencies
- `AIProviderInterface` (Phase 1)
- `build_runner` (for generated files)
- `freezed` (for immutable models)

### ⚠️ Risks
1. **Registry Bloat** – Too many providers may slow down UI.
2. **Validation Complexity** – Custom providers may have inconsistent capabilities.
3. **Persistence Conflicts** – Hive may conflict with existing provider storage.

### ✅ Acceptance Criteria
- [ ] Registry can store 100+ providers without performance degradation.
- [ ] All providers implement `AIProviderInterface`.
- [ ] Registry persists across app restarts.
- [ ] UI supports add/remove/edit providers.
- [ ] No analyzer errors.

### ⚖️ Estimated Complexity
**Medium** (3-5 days)

---

## Phase 2B: Automatic Model Discovery
### 🎯 Goal
Automatically detect and configure providers based on:
- OpenAI-compatible endpoints
- Custom endpoint formats
- Provider capabilities

### 📁 Expected Files
| **File** | **Purpose** |
|----------|-------------|
| `lib/features/providers/domain/services/discovery_service.dart` | Discovery logic |
| `lib/features/providers/domain/entities/discovery_result.dart` | Discovery result model |
| `lib/features/providers/data/sources/discovery_data_source.dart` | HTTP discovery requests |
| `lib/features/providers/presentation/screens/discovery_screen.dart` | UI for discovery results |

### 🔗 Dependencies
- `ProviderRegistry` (Phase 2A)
- `AIProviderInterface` (Phase 1)
- `Dio` (HTTP requests)

### ⚠️ Risks
1. **False Positives** – May detect non-providers as valid.
2. **Network Latency** – Discovery may take too long.
3. **Rate Limiting** – Providers may block discovery requests.

### ✅ Acceptance Criteria
- [ ] Detects OpenAI-compatible endpoints automatically.
- [ ] Detects custom endpoint formats (Ollama, LM Studio).
- [ ] Returns structured `DiscoveryResult` with capabilities.
- [ ] UI shows discovery progress and results.
- [ ] No analyzer errors.

### ⚖️ Estimated Complexity
**High** (5-7 days)

---

## Phase 2C: Community Provider Catalog
### 🎯 Goal
Enable users to:
- Import/export provider packs
- Use community-shared providers
- Contribute to a global provider catalog

### 📁 Expected Files
| **File** | **Purpose** |
|----------|-------------|
| `lib/features/providers/domain/entities/provider_pack.dart` | Provider pack model |
| `lib/features/providers/domain/services/pack_service.dart` | Pack import/export logic |
| `lib/features/providers/data/sources/pack_data_source.dart` | Pack persistence (JSON) |
| `lib/features/providers/presentation/screens/pack_screen.dart` | UI for pack management |
| `lib/features/providers/presentation/widgets/provider_catalog.dart` | Community catalog UI |

### 🔗 Dependencies
- `ProviderRegistry` (Phase 2A)
- `DiscoveryService` (Phase 2B)
- `FilePicker` (for import/export)

### ⚠️ Risks
1. **Security** – Malicious provider packs may contain harmful endpoints.
2. **Validation** – Packs may contain invalid providers.
3. **UI Complexity** – Catalog may become overwhelming.

### ✅ Acceptance Criteria
- [ ] Users can import/export provider packs (JSON).
- [ ] Packs are validated before import.
- [ ] UI supports browsing community catalog.
- [ ] No analyzer errors.

### ⚖️ Estimated Complexity
**Medium** (4-6 days)

---

## Phase 2D: Automatic Free Provider Discovery
### 🎯 Goal
Automatically discover and rank free providers based on:
- Health checks
- Speed benchmarks
- Model availability
- Community ratings

### 📁 Expected Files
| **File** | **Purpose** |
|----------|-------------|
| `lib/features/providers/domain/services/health_service.dart` | Health checking |
| `lib/features/providers/domain/services/benchmark_service.dart` | Speed benchmarking |
| `lib/features/providers/domain/services/ranking_service.dart` | Provider ranking |
| `lib/features/providers/presentation/screens/ranking_screen.dart` | UI for ranked providers |
| `lib/features/providers/data/sources/health_data_source.dart` | Health check persistence |

### 🔗 Dependencies
- `ProviderRegistry` (Phase 2A)
- `DiscoveryService` (Phase 2B)
- `PackService` (Phase 2C)

### ⚠️ Risks
1. **Benchmark Reliability** – Results may vary by network.
2. **Provider Churn** – Free providers may disappear.
3. **Privacy** – Health checks may expose user IP.

### ✅ Acceptance Criteria
- [ ] Health checks run automatically.
- [ ] Benchmarks measure speed and reliability.
- [ ] Providers are ranked by performance.
- [ ] UI shows ranked providers with metrics.
- [ ] No analyzer errors.

### ⚖️ Estimated Complexity
**Very High** (7-10 days)

---

## 📌 Phase 2 Readiness Checklist
- [x] Phase 1 architecture protected
- [x] CI/CD pipeline green
- [x] Analyzer: 0 errors, 0 warnings
- [x] Documentation updated
- [x] Git tag `v0.1-phase1-complete` created
- [x] `PHASE2_PLAN.md` created
- [ ] Phase 2A: Provider Registry (first task)

### 🚀 Suggested First Task
**Phase 2A: Provider Registry**
- Create `ProviderRegistry` model (`freezed`).
- Implement `ProviderRegistryService` (add/remove/update).
- Add Hive persistence.
- Create Riverpod provider for state management.
- Build UI for registry management.

---