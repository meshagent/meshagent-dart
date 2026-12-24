## [0.63.0]
- Added typed thread artifacts, attachment references, previews and file access for project and room agents.
- Added stable Studio links and a frame API that keeps credentials out of URLs.
- Added managed-agent artifact and skills toolkit options and read-only views of streaming chat messages.
- Added room-scoped file clients for managed agents. The legacy `~` selector remains available as a deprecated alias.
- Added support for reading and updating private metadata on your own profile.
- Removed the deprecated `admission` project setting for external room admission controllers.

## [0.62.0]
- Added `roomPoolManager` and `networkAdmin` project roles to the Dart SDK constants, enum, role lists, labels, and relation parsing.
- Added an `onSubmitted` callback to multi-select autocomplete and subject-selection widgets, allowing consumers to submit after keyboard selection or typed-value validation.

## [0.61.5]
- Added detailed signup-offer redemption results containing applied credits and validated optional call-to-action URLs while preserving the existing redemption API.
- Enhanced shared subject-selection widgets with project-user search, multi-email invitations, asynchronous resolution, and improved focus and selection handling.

## [0.61.4]
- Stability

## [0.61.3]
- Stability

## [0.61.2]
- Added configurable fast or high read consistency through `withConsistency`.
- Added project-creation event streaming and project creation-status retrieval with backward-compatible responses.
- Added signup-offer redemption that returns applied credit in cents.
- Added reusable JSON Server-Sent Events parsing for API event streams.

## [0.61.1]
- Added wildcard `run_as` scope support, defaulting to all project-permitted scopes while preserving explicit scope restrictions.
- Added authenticated MeshAgent toolkit connections using `auth: run_as` and `base_path`.
- Added continuation-token pagination and optional total-count requests for project scheduled-task listings.

## [0.61.0]
- Added `inviteProjectMember` for inviting project members by email with an optional redirect URL.
- Added an optional `saveCard` parameter to credit checkout requests.
- Improved chat-thread rendering with agent display names, participant-aware headers, accurate turn-duration summaries, normal completion handling, and improved sub-second duration formatting.
- Standardized Markdown and code typography, including bundled DM Mono font resolution.

## [0.60.6]
- Stability

## [0.60.5]
- Stability

## [0.60.4]
- Stability

## [0.60.3]
- Stability

## [0.60.2]
- Added optional room scoping to managed-agent CRUD, listing, connection, route, and session APIs.
- Added room-agent identifiers and storage-name handling, plus room-aware route backend targets.

## [0.60.1]
- Added HTTP as a room toolkit transport, with native handling for JSON, text, files, binary data, links, errors, and empty responses while preserving SSE and WebSocket transports.

## [0.60.0]
- Added optional offer-code support to project creation and a method to redeem signup offers.
- Added embedded Stripe billing checkout support for subscriptions and credit purchases, including optional card saving.

## [0.59.10]
- Stability

## [0.59.9]
- Stability

## [0.59.8]
- Stability

## [0.59.7]
- Stability

## [0.59.6]
- Stability

## [0.59.5]
- Stability

## [0.59.4]
- Added reconnect-time room authorization through `RoomConnectionTokenProvider`, with target validation and support for renewed participant tokens.
- Added participant-token expiry controls and OAuth client service-account bindings.
- Added per-turn MCP connector preparation and short-lived secret-proxy capability support, reducing exposure of long-lived proxy credentials.
- Added bounded Arrow IPC decoding budgets for values and buffers, including compressed buffers and dictionary deltas.
- Added bounded, isolate/worker-backed regular-expression searching for room-storage tools.
- Added YAML key hashing and equality complexity limits with cycle and alias handling.
- Improved dataset filter literal escaping for strings, dates, JSON values, and structs.
- Improved webhook authentication by honoring `MESHAGENT_WEBHOOK_SECRET` and validating the transmitted payload bytes.
- Improved room connection error status propagation and retry classification for unauthorized, forbidden, missing, and locked rooms.

## [0.59.3]
- Stability

## [0.59.2]
- Stability

## [0.59.1]
- Stability

## [0.59.0]

- Added room- and managed-agent-scoped REST clients for files, datasets, SQLite, services, routes, feeds, storage, sessions, scheduled tasks, queues, and toolkits.
- Added mailbox sending, delivery inspection, delivery events, and typed email request models.
- Added typed toolkit invocation over SSE and WebSockets, including streamed input and output.
- Added HTTP room-data support for dataset and SQLite operations with Arrow IPC streaming and multipart transfers.
- Added site-scoped file targets, service telemetry retrieval, scheduled-script diagnostics, and connection client metadata.
- Removed unscoped top-level file access. Use the `files` property on a room or managed-agent client.

## [0.58.2]
- Updated Dart `listVersions` to transparently fetch paginated dataset histories while preserving oldest-to-newest results and compatibility with older servers.

## [0.58.1]
- Managed Agent route specifications now support IAP-protected file content while continuing to reject service-port options.

## [0.58.0]
- Stability

## [0.57.2]
- Stability

## [0.57.1]
- Added optional ETag matching to Dart file uploads, including validation that the ETag is non-empty.

## [0.57.0]
- Files uploads now accept an optional `ifMatch` ETag for conditional replacement; use `stat()` to read the current ETag.
- Added typed Dart models and client methods for room storage connection management, including authenticated and anonymous S3, Google Cloud Storage, and Azure configurations.
- Added Dart support for registering existing external Lance datasets as read-only room tables.

## [0.56.2]
- Breaking change: effective-access requests now require a roles list and send roles separately from capability relations.

## [0.56.1]
- Stability

## [0.56.0]
- Added support for the login-branding API route.

## [0.55.2]
- Stability

## [0.55.1]
- Added SQLite replication modes and settings, create-time replication options, database-settings retrieval and updates, and explicit database flushing.

## [0.55.0]
- Added SQLite replication mode, flush interval, database settings, and explicit flush APIs.
- Stability

## [0.54.2]
- Stability

## [0.54.1]
- Stability

## [0.54.0]
- Stability

## [Unreleased]
- Added stable, access-controlled Studio links and a frame API for embedding artifacts without credentials in URLs.
- Added room-authorization token providers for reconnects and preserved issuer HTTP status diagnostics.
- Files uploads now accept an optional `ifMatch` ETag for conditional replacement; use `stat()` to read the current ETag.
- Added `RoomClient.withAnonymous` with persistent anonymous sessions and fresh credentials on reconnect. Existing WebSocket clients now accept token providers.
- WebSocket download URL creation now requires both read and explicit presign permission. Legacy storage grants do not delegate public URLs; use authenticated downloads or an explicit file policy. OAuth participant tokens retain file-action scopes and IAM path exclusions.
- Participant storage grants now carry typed file policies, with separate actions, excluded subtrees, ordered read-only rules, and path-component matching. Policies survive signed-token round trips.
- Added discovered room/managed-agent REST file clients through `Meshagent.files`, with streaming transfer, cancellation, pagination, metadata, permission snapshots, copy/move, deletion, directories and presign requests. Shared HTTP transports now receive the current token provider credentials.
- Added room/agent OAuth file scopes and agent resource scopes. File-only grants no longer advertise runtime permissions.
- Added SQLite `executeSqlBatch` with typed commands, atomic ordered execution, and mixed statement/query results.
- Added project-scoped profile reads and writes, typed profile views and inheritance fields, and sysadmin global user search and editing. Project user listings default to merged profiles.
- Added user profile metadata and string annotations to project-member models, plus optional `metadata`, `annotations`, and `projectId` parameters on `updateUserProfile`. Omitted fields are preserved; supplied maps replace their previous contents.
- Added `user_profile_editor` role constants and role parsing support. Project owners and admins inherit project profile editing; ordinary users can edit their own global names and metadata.
- Managed Agent routes can publish public or IAP-protected file paths. A signed-in browser can reuse its IAP cookie at `/.well-known/meshagent/agent/connect`.

## [0.53.5]
- Added typed project and global profile models, `project`, `user`, and `merged` views, project-local profile updates with inheritance, and sysadmin user search and profile administration.
- Project member listings now default to merged profile data.
- Project profile updates require `user_profile_editor`; global profile access is self-only and global annotations require sysadmin APIs.

## [0.53.4]
- Stability

## [0.53.3]
- Stability

## [0.53.2]
- Added typed project profile views, inheritance fields, profile models, sysadmin user search, and global profile administration.
- Project updates now modify project-local overrides and require `user_profile_editor`; global profile access is self-only and global annotations require sysadmin APIs.

## [0.53.1]
- Stability

## [0.53.0]
- Added user profile metadata and annotations to project-member models, plus optional metadata, annotations, and project ID options for profile updates.
- Added the `user_profile_editor` role to role constants, parsing, serialization, and assignment support.
- Improved video preview lifecycle handling and added manual retry behavior for failed playback.
- Added `video_player_platform_interface` `^6.7.0` as a development dependency.

## [0.52.4]
- Stability

## [0.52.3]
- Added an exported developer typography API with bundled Source Code Pro styling for terminals, container logs, and trace viewers.

## [0.52.2]
- Added an `includeRoles` option to project-member queries, allowing consumers to omit role details while retaining typed user profiles.

## [0.52.1]
- Added typed custom-domain models and CRUD methods, including DNS authorization records, routing records, certificate state, availability, pagination, and wildcard detection.
- Added custom-domain role constants so the Dart SDK can express route-level custom-domain permissions.

## [0.52.0]
- Added custom-domain models and client methods for create/get/list/delete, including DNS record and provisioning status data plus custom-domain project roles.
- Route specs now support `notFound` and `unavailable` fallback fields.

## [0.51.5]
- Stability
- Route models now expose `notFound` fallback content for content routes and `unavailable` fallback content for service routes.

## [0.51.4]
- Stability

## [0.51.3]
- Stability

## [0.51.2]
- Stability

## [0.51.1]
- Stability

## [0.51.0]
- Dart clients now expose stable room lifecycle diagnostics and mailbox delivery tracking, with matching public test coverage.
- Flutter-facing Dart packages switched the web code editor to Lapce, upgraded the editor/runtime stack, and removed runtime font dependencies from Flutter builds.
- Dependency updates include `livekit_client 2.10.0`, `lapce_editor_flutter 0.1.1`, and `super_drag_and_drop`/`super_clipboard`/`super_native_extensions 0.10.0-dev.2`; `meshagent-flutter-shadcn` now requires Dart `^3.12.0`.

## [0.50.1]
- Flutter developer-console launches now inject Anthropic, Grok, and XAI API keys alongside the existing OpenAI and Meshagent tokens so agent containers can talk to every supported provider.

## [0.50.0]
- The Dart client now exposes `connectLlm`, LLM quota defaults and state, `llm_quota_manager`, and room and service `enabled` state.
- Room connections now surface a dedicated disabled-room error, and access subjects can be serialized without synthetic IDs.
- Chat clients can request per-turn LLM authorization via a provider callback, reject expired tokens, and keep attachment-only content in thread ordering.
- Flutter chat widgets now support attachment-aware save flows, custom message options, markdown and link handlers, and richer file and image previews.

## [0.49.1]
- Stability

## [0.49.0]
- Added typed service enable/disable state with backward-compatible enabled defaults.
- Breaking: `createProject` no longer accepts inline settings; project settings are now document-based (`get/set/delete`) with `room_roles` support.
- Route path models now support either a service port or room-content target, with CORS, index, IAP, and compression options, and require exactly one target.
- `RoomRole` now includes `guest`, and missing project-settings documents return `null`.

## [0.48.1]
- Stability
- Added typed room-content route targets with subpath, CORS, index serving, IAP, and Brotli-by-default compression options.

## [0.48.0]
- Added Dart client support for device sessions, storage volumes, mounts, and room-server volume operations.
- Improved repository image listing pagination and room-server client behavior.
- Reworked Flutter-facing chat and tool rendering so threaded and injected messages preserve order and display correctly.
- Refreshed shared Dart package dependencies for the new client surface and Builder/desktop-updater integrations.

## [0.47.1]
- Added monotonic room-volume expansion to the account client for controller-reconciled capacity changes.
- Changed room mount discovery to return typed room/container consumers without exposing internal source paths, and added typed container mount specs to listed containers.
- Added duplex messaging stream subscriptions and aligned replay pending-state behavior across the Dart chat clients so completed replay inputs stay resolved and pending work clears consistently.
- Reworked room client and participant-token handling to match site-only room access and the newer ordered dispatch and close behavior.
- Expanded Dart SDK test coverage for messaging presence, stream latency, token validation, and replay handling.

## [0.47.0]
- Improved Dart room client messaging and startup behavior, including the Rust tunnel-backed room routing path.
- Hardened managed-agent and V1 thread flows, including activation, replay, uninstall lifecycle, and preview-link decoding.
- Expanded chat and thread rendering for ask-agent flows, dataset threads, and thread typography.
- Added and strengthened SDK tests for messaging, managed-agent clients, file previews, and chat thread state.

## [0.46.3]
- Added `Meshagent.getProjectSettings(projectId)` to fetch project settings from the API and return them as a JSON map.
- The Dart service webhook helper now merges optional headers with null-aware spread semantics.

## [0.46.2]
- Stability

## [0.46.1]
- Breaking change: `ServicesClient.list()` now returns the combined services-and-runtime-state result instead of a plain service array, so callers must read the `services` field for the old list-only behavior.

## [0.46.0]
- Stability

## [0.45.9]
- Breaking change: `SecretVersion.encryptionKeyId` was removed from the generated client models.
- Room server clients now expose typed service runtime state via `list()`, including `ServiceRuntimeStatus` and per-port liveness records, and `PortNum` now compares by value.
- The dev terminal and trace-viewer package now uses a Ghostty-backed controller/view API, bundles the `libghostty` 0.0.10 WASM runtime, and formats durations in milliseconds with improved span handling.
- The deprecated `meshagent_flutter_widgets` and `meshagent_luau` packages were removed.

## [0.45.8]
- Stability

## [0.45.7]
- Updated Dart SDK package dependency versions and release metadata for the published Dart APIs.

## [0.45.6]
- Aligned the core Dart SDK packages and their inter-package dependencies across the Dart, service, arrow, agents, Flutter, and Luau surfaces.

## [0.45.5]
- Fixed the status counter wheel animation so digits wrap smoothly during transitions and no longer glitch at rollover.

## [0.45.4]
- Stability

## [0.45.3]
- Added `pull_secret` support for service container specs, service-account `view` filtering, and surfaced service runtime startup errors plus lifecycle events in Dart clients.
- Improved dataset-thread shutdown so close operations do not hang on long-running subscriptions or refresh work.
- Updated injected chat-client handling so new threads wait for agent readiness and refresh when the agent participant changes.
- Enforced id-only secret payload validation, which breaks older named-secret service specs.

## [0.45.2]
- Added `pull_secret` support to service container specs and exposed service runtime startup errors plus lifecycle events in Dart clients.
- Added `view` support to service-account listing and tightened service-spec validation so pull secrets must be id-only, which breaks legacy named-secret payloads.
- Improved dataset thread storage shutdown so close operations do not hang on long-running subscriptions or refresh work.

## [0.45.1]
- `listServiceAccountsPage` now accepts a `view` parameter so Dart callers can request personal or full service-account listings.

## [0.45.0]
- Added `pull_secret` to service container specs and exposed service runtime startup errors and lifecycle events in the Dart room client.
- Enforced id-only secret payloads, rejecting legacy secret fields, which is a breaking change for older service specs.
- Updated service-state and room-client tests to cover the new runtime fields and secret handling.

## [0.44.13]
- Added `ChatThreadCustomInputBuilder` and `ChatThreadInputConfig` so callers can replace the default composer while still reusing thread state, attachment handling, audio hooks, and menu wiring.
- Added `ThreadTypographyOverride` and helper APIs to customize thread fonts, spacing, colors, link styling, code blocks, inline code, markdown headings, and attachment/error surfaces.
- Extended chat bubble and message widgets with border color and typography override support for finer-grained rendering control.
- Exported the new typography and composer primitives through the SDK surface.

## [0.44.12]
- Added shared profile and session support for native auth flows, including profile switching and environment-aware API URL overrides.
- Added realtime audio output and refreshed voice session state, controls, and waveform rendering behavior.
- Improved meeting layout responsiveness and right-sidebar behavior.
- Powerboards config handling now sources the mail domain from runtime configuration instead of a fixed value.

## [0.44.11]
- Stability

## [0.44.10]
- Stability

## [0.44.9]
START SUMMARY OF NODEJS API CHANGES END SUMMARY OF NODEJS API CHANGES
START SUMMARY OF PYTHON API CHANGES END SUMMARY OF PYTHON API CHANGES

## [0.44.8]
- Stability

## [0.44.7]
- Stability

## [0.44.6]
- Updated `code_forge` to 9.10.0 and `code_forge_web` to 2.10.0, and removed the git override so the Flutter package now resolves `code_forge_web` from pub.dev.

## [0.44.5]
- Chat thread attachments and pending attachment previews now use stable widget identities, preserving image and file preview state across rebuilds and tab changes.

## [0.44.4]
- `AgentMessage` now carries arbitrary metadata and round-trips it through JSON parsing and serialization, preserving provider-specific payloads such as encrypted reasoning content.

## [0.44.3]
- Fixed animated status counters in the Flutter chat UI so large byte and count jumps render correctly without runaway digit growth.

## [0.44.2]
- Messaging chat clients now track agent participant presence and room status more accurately, distinguish first connect from reconnect, and reopen open thread sessions after reconnect.
- Thread storage repositories now resubscribe and refresh thread lists after a reconnect, restoring watched-thread state automatically.
- Agent connection status is no longer fanned out into open thread sessions, preventing duplicate status messages from appearing in reopened chats.

## [0.44.1]
- Stability

## [0.44.0]
- Added thread watch/unwatch messages plus multiple thread-storage support to the Dart agent client API.
- Chat session state now preserves created timestamps and resets replay state correctly when reopening threads, improving message ordering and pending-input handling.
- Updated agent message modeling to carry richer thread metadata for live assistant, mail, and storage-aware workflows.

## [0.43.4]
- `AgentMessage` now serializes `created_at` and restores it from incoming payloads so Dart agents keep message timestamps across round trips.
- `AgentMessageEvent` now carries its own timestamp, supports listeners, and keeps merged payloads aligned with the original event time.
- `MessagingChatClient` now routes participantless thread lifecycle updates and preserves room message timestamps when turning messages into session events.
- UI helpers now support an injectable reference time for relative labels, show seconds for recent timestamps, and expose more resilient dataset row timestamp resolution.

## [0.43.3]
- Stability

## [0.43.2]
- Added optional backend fields throughout `meshagent-agents-dart` messages and chat session methods, enabling multi-backend conversations and model changes.
- Added IAP-aware websocket helpers in `meshagent-api`, including `WebSocketClientProtocol.withIAP()` and Authorization-header based room connections instead of token query parameters.
- Breaking: websocket room auth now uses `meshagent-agent.<token>` instead of `bearer.<token>`.
- Expanded `meshagent_flutter_desktop_updater` with update-check dialog, controller-scope, and menu-copy exports for desktop apps.

## [0.43.1]
- Added IAP room websocket support to the Dart agent chat client.
- Reworked the Flutter chat and thread components to load thread lists through `MessagingChatClient` and `AgentThreadStorageRepository` instead of direct document mutation.
- Added the desktop update bridge APIs used by Flutter apps for update checks on macOS and Windows.

## [0.43.0]
- Room websocket clients now support IAP connections through `withIAP()` helpers, nullable tokens, and the new auth flow that avoids query-string token handling.
- Agent and chat payloads now carry backend metadata through thread starts, turn starts, model changes, and realtime audio commits.
- The shared Dart UI/tooling packages now understand backend-aware model lists, unified diff previews, and Codex diff tool calls, and the desktop updater exports reusable dialog and scope helpers.

## [0.42.2]
- Added container and build model fields for image IDs, runtime stats, exit status details, and published build image metadata.
- Added `waitForExitStatus` alongside `waitForExit`, preserving the existing exit-code convenience while exposing richer exit information.
- Updated container list parsing to consume the new metadata fields in responses without breaking existing callers.

## [0.42.1]
- Stability

## [0.42.0]
- Added project lookup by key.
- Container and room APIs now model ports as structured `containerPort`/`hostPort` pairs, which is a breaking response-shape change for container listings.
- `RoutePath` and `PortSpec` now support `stripPrefix` and `hostPort`, and room service MCP URL resolution uses `hostPort` when present.
- Room creation now serializes permissions correctly and preserves annotations.
- Container creation now accepts a `template` option.

## [0.41.10]
- Stability

## [0.41.9]
- Stability

## [0.41.8]
- Stability

## [0.41.7]
- Stability

## [0.41.6]
- Extended the Dart storage client `downloadUrl` API with an optional `download` flag for inline versus attachment links.

## [0.41.5]
- Stability

## [0.41.4]
- Stability

## [0.41.3]
- Stability

## [0.41.2]
- The Dart backend-agent sample now exposes a hosted local toolkit with `ping`, `status`, and `echo`, verifies the toolkit through room tool calls, and persists a small proof payload once validation succeeds.

## [0.41.1]
- Dart feed subscription models and create/update methods now carry an optional `filenameDatetimeFormat` through the client.

## [0.41.0]
- Route APIs now use `RouteSpec`, support room or agent backends, and still parse legacy route payloads.
- Managed-agent chat/session APIs now support thread listing, thread lifecycle events, and attachment names.
- `AgentsClient.invoke` no longer accepts `callerContext`, and `ToolStreamOutput` now carries `inputClosed`.
- Toolkit metadata serialization no longer includes `thumbnailUrl` or `pricing`.
- The SDK's Dart bridge packages were refreshed to align the generated models and interop helpers with the new route and managed-agent shapes.

## [0.40.3]
- Added `meshagent-agents-dart`, a websocket-backed agent chat package with rich agent message types, thread storage, and pending-input/session management.
- Expanded the core Dart client with route-spec CRUD/listing, agent sessions, managed-agent secret APIs, and agent route queries.
- Added the reusable Flutter desktop updater package.
- Added third-party dependencies `msgpack_dart ^1.0.1`, `uuid ^4.5.1`, and `web_socket_channel ^3.0.3`.

## [0.40.2]
- Adjusted chat input trailing controls so they render directly when no footer is present, preserving the expected layout without the extra expansion wrapper.

## [0.40.1]
- Stability

## [0.40.0]
- Added a platform-specific websocket connector so the Dart SDK uses native I/O websocket handling where available.
- Extended the Dart protocol and room-server client to cover the updated realtime flow, including audio/WAV content support.
- Refreshed Dart Arrow helpers and protocol tests to match the revised thread and event schema.

## [0.39.9]
- Updated Dart SDK chat components to omit context rendering when no context is available.
- Added dataset table rename support to Dart dataset/chat flows.
- Improved dataset path restoration support in Dart dataset chat threads.
- Added dataset thread storage support to Dart SDK chat/dataset wiring.
- Enhanced Dart SDK usage graph/reporting UI for hour-level usage breakdown and additional usage reports.

## [0.39.8]
- Added `renameTable` to `DatasetsClient`, invoking the server `rename_table` operation with `name`, `newName`, optional `namespace`, and optional `branch`

## [0.39.7]
- Added `getSysadminUsage` to the Dart SDK client to fetch sysadmin usage reports with filters (start/end, interval, report, project/provider/model/usage type/client, and annotations).
- Added a Dart test validating request query parameters and the parsed response shape.
- Updated the Dart SDK package dependency alignment (including `meshagent_dart_arrow`) to the new SDK version.

## [0.39.6]
- `FileDropArea` now supports an optional `multiple` parameter to stop after the first dropped file when set to `false`.
- Table cell alignment rendering no longer treats boolean values as a special-case alignment path.
- File browser selection behavior was updated (clears previous selection before adding a new one, and centers the layout vertically).

## [0.39.5]
- Extended table status to track `loadedByteCount` and include formatted byte counts in the loading/secondary status labels

## [0.39.4]
- Breaking: Dart scheduled-task client models and requests now use `ScheduledTaskSpec`-based structures (queue vs container targeting) instead of separate payload/queue/schedule fields.
- Added Dart scheduled task run models and run-page support so consumers can list scheduled-task executions with status, attempt count, and timestamp fields.
- Updated Dart scheduled-task serialization to align with the server contract (including required `roomId` handling).
- Code editor integration updated to the new `code_forge` / `code_forge_web`-based editor widgets, including platform-specific selection.
- Terminal UI updated with a shared themed terminal view wrapper for consistent font/cursor/padding behavior.
- Dependency updates in the Dart SDK packages: `shadcn_ui` bumped to `^0.54.0`, `web` bumped to `^1.1.1`, `code_forge` added as `^9.9.0`, `code_forge_web` added as `^2.4.0`, and `re_editor` removed.

## [0.39.3]
- Added `UsageGraph`/`UsageGraphPoint` to the Flutter Shadcn package for interval-based usage visualization (including periodStart-aware hover labeling and reference/average calculations).
- Updated the Shadcn data grid clipboard behavior to better support single-cell selection (more direct clipboard writes and raw value handling).
- Dart client now supports paginated “page” models for repositories, project secrets (plus legacy secret paging), services (including room-scoped services), API keys, and webhooks, with `count`/`offset` inputs and `total` outputs.
- Dart client list parsing is more robust (typed map casting and safer handling of `total`/list fields from API responses).
- Exported the new usage graph components from the Flutter Shadcn SDK entrypoint.

## [0.39.2]
- Updated Dart/Flutter SDK package versions and internal dependency constraints to `0.39.1` (from `0.39.0`) across the `meshagent` Flutter-related packages (e.g. `meshagent_flutter`, `meshagent_flutter_auth`, `meshagent_flutter_shadcn`, `meshagent_super_editor`, `meshagent_flutter_dev`, and related SDK packages).

## [0.39.1]
- Added paged response model types (e.g., `MailboxesPage`, `RoutesPage`, `FeedsPage`, `ScheduledTasksPage`, plus related paging models for users/rooms/grants/OAuth clients).
- Added `Meshagent` Dart client methods for paged listing (e.g., `listMailboxesPage`, `listRoutesPage`, `listFeedsPage`, `listRoomsPage`, `listRoomGrantsByUserPage`, `listUniqueUsersWithGrantsPage`, `listOAuthClientsPage`, `listScheduledTasksPage`) with `count`/`offset`/`filter` support and `total`.
- Updated existing Dart list methods to route through paging and accept `count`/`offset`/`filter` options, with default page-size behavior updated (default page size changed from the prior smaller default behavior).

## [0.39.0]
- Added expanded dataset index management support to the Dart datasets client, including index configuration/remapping and richer index metadata.
- Added dataset SQL cancellation support to Dart datasets client operations, including typed cancel status/results.
- Applied “database” -> “datasets” terminology and API/tooling updates across Dart clients (breaking for prior database-named usage).
- Updated Dart clients to support improved usage/cost reporting plumbing (usage export/annotations) and enhanced LLM proxy “pipes” plus custom LLM usage tracking.
- Added/updated the Dart Arrow package for Arrow body compression with VM/web support and interop coverage.
- Updated Dart SDK pricing-related surfaces to include gpt-5.5 model release pricing.

## [0.38.4]
- Added `delete({projectId, path})` to the Dart `Meshagent` client for project storage deletion (`/projects/:project_id/storage/delete`), throwing `NotFoundException` on 404.

## [0.38.3]
- Breaking: `ContainerImage` now exposes `references`/`preferredRef` plus timestamps/media type instead of `tags`/`size`, and `inspectImage` returns manifests/layers with content size.
- Meshagent client adds `canUseLlmProxy` and current-user LLM proxy usage, plus usage filters (users/room/provider/model/usage type).
- Participant models now emit change notifications on attribute and online status updates for reactive UI binding.
- Flutter dev containers UI adds image inspection sheets and updated summary columns (reference and updated time).
- Flutter shadcn adds email parsing with multi-select autocomplete/select-users dialog, and thread list views now react to participant changes.

## [0.38.2]
- RoomContainer now includes a `ports` list parsed from server responses.
- Flutter dev container table displays container ports using the updated container model.

## [0.38.1]
- Breaking: `updateUser` now requires `canUseLlmProxy`, and user-management calls accept the new permission flag.
- Flutter meeting connections now enable camera and microphone in parallel to improve join behavior and keep pending media state accurate.
- Dart examples were refreshed to use the `websocketProtocol` helper for room connections, add `SimpleValue` types and richer element descriptions in schema examples, and remove the schema-registry example.

## [0.38.0]
- Added `llm_proxy` to the full OAuth scope set.
- Breaking: `LoginScope` now defaults to the full OAuth scope rather than `profile` only.

## [0.37.2]
- Stability

## [0.37.1]
- Meeting controls now detect camera and microphone availability, track unavailable state, and reflect it in toggle styling and device settings.
- Added shared theme colors (custom green and foreground) and exported them from the Flutter package.
- Voice transcript paths now use human-friendly local timestamp filenames with helpers to format legacy transcript names.
- Transcript viewer now shows a header with date/time/duration, participant avatars, and per-segment timecodes using participant roles.
- Breaking: `TranscriptSegment` now requires a transcript start time parameter to render timecodes.

## [0.37.0]
- Breaking: Datasets client now supports `json`, `uuid`, `list`, and `struct` types with typed wrappers (DatasetJson/DatasetStruct/DatasetExpression/DatasetDate/UuidValue); list/struct values must be wrapped and SQL params use the new encoding.
- Breaking: Containers build now streams build contexts (start/data chunks) with `mountPath`/`chunks` and removes `startBuild`.
- Breaking: Toolkit/hosting refactor replaces RemoteToolkit with HostedToolkit/startHostedToolkit, removes ToolkitConfig and `supports_context`, and introduces room-bound toolkits with validationMode.
- Added MCP connector discovery helpers and chat UI capability negotiation (tool-choice and MCP selection) in Flutter Shadcn components.
- Participant tokens now support LLM grants, preserve extra payload fields, and ApiScope defaults include LLM.

## [0.36.3]
- Storage client now supports move operations and emits file moved events.
- Secrets client now supports existence checks.
- Project user add calls now omit permission fields unless explicitly set.
- Flutter shadcn file preview now loads markdown/PDF/code directly from room storage and surfaces download URL errors.

## [0.36.2]
- Breaking: Removed share-connect API from the Dart client (`connectShare` / RoomShareConnectionInfo).
- Added full OAuth scope constants and exported them from the main `meshagent` library.
- Auth defaults changed to `profile`; the Dart client now raises `ForbiddenException` on 403 profile access and Flutter auth signs out/restarts login (sign-out clears cached user).

## [0.36.1]
- File preview/viewer now recognizes `.thread` files as chat threads and renders them with the thread viewer rather than custom viewers.

## [0.36.0]
- Added room registry APIs and Flutter developer console UI for listing, retagging, and deleting registry images.
- Dart service models now include config mounts and agent email/heartbeat settings with typed prompt content.
- Breaking: container API key provisioning was removed from Dart container specs.
- Service template container mounts now round-trip project, image, file, empty-dir, and config mounts.
- Flutter chat threads now keep attachment-only messages visible and filter unsupported event kinds consistently.
- Service template editor now defaults enum variables to valid values and normalizes invalid selections.
- Added `visibility_detector` ^0.4.0+2 as a Flutter Shadcn dev dependency.

## [0.35.8]
- Live trace viewer and developer console now support trace search filtering across span metadata while preserving parent/child context.
- File preview components now reload code from room/url/text with error handling, load PDFs from room storage, improve image loading/error states, and recognize plaintext files as code.
- Context menus can optionally center within boundaries and refresh anchors on viewport changes.
- Dart SDK examples updated to use storage upload and decode bytes, with cleanup of empty example stubs.

## [0.35.7]
- Added container build lifecycle support in the Dart SDK (start/build returning `build_id`, list/cancel/delete builds, build logs, image load) plus exec stderr streaming and stricter status decoding.
- Breaking: container build APIs now return build IDs and BuildInfo fields changed; container stop defaults to non-forced.
- Added storage upgrades: `stat`, upload MIME-type inference, storage entries now include created/updated timestamps, and stricter download metadata validation.
- Added secrets client enhancements: async OAuth/secret request handlers, optional client ID, flexible get/set secret by id/type/name, and requestOAuthToken returns null when no token is provided.
- Added database version metadata (TableVersion now includes metadata) and improved where-clause encoding.
- Added RoomClient helpers to inspect participant tokens and API grants.
- Breaking: messaging stream APIs removed (stream callbacks and MessageStream types); use streaming toolkits instead.

## [0.35.6]
- Dart StorageClient now honors server-provided `chunk_size` pull headers when streaming uploads.
- Flutter developer tools now sort containers by name/image/starter for stable ordering, and the trace viewer deduplicates span updates with improved timeline layout and timestamp formatting.
- New coordinated context-menu system adds adaptive anchoring and shared controller coordination across chat, attachments, and file previews.
- Chat UI refinements improve reaction/attachment menus, action visibility timing, and context-menu boundaries for cleaner interactions.
- Meeting controls are redesigned with pending mic/camera states, error toasts, responsive layouts, and a unified device settings dialog.
- Participant tiles now use camera publications and updated overlays, while voice agent calling adds start-session error handling and responsive waveform/controls.

## [0.35.5]
- Chat threads now keep a dedicated scroll controller and auto-scroll to the latest message after send.
- Chat bubble context menus now coordinate a single active menu and close on outside taps, with improved controller cleanup.

## [0.35.4]
- Stability

## [0.35.3]
- Stability

## [0.35.2]
- Stability

## [0.35.1]
- Flutter dev tooling now provides a mount-aware terminal launch dialog for image/container sessions (room/image mounts) and integrates it into the developer console, with improved image list sorting/labels.
- Flutter ShadCN attachment previews now key by file path and surface upload failures with toast + destructive styling.

## [0.35.0]
- Managed secret APIs were added with project/room CRUD, base64 payloads, managed secret models, and external OAuth registration CRUD for project and room scopes.
- Meshagent client now accepts an optional custom HTTP client, and legacy secret helpers now wrap the managed secret APIs.
- Room memory client now provides typed models and operations for inspect/query/upsert/ingest/recall/delete/optimize, including decoding of row-based results and binary values.
- Breaking: chat thread widgets now support toggling completed tool-call events, and `ChatThreadMessages` requires a `showCompletedToolCalls` flag (with `initialShowCompletedToolCalls` on `ChatThread`).

## [0.34.0]
- WebSocket protocol now surfaces close codes/reasons via a dedicated exception, and RoomServerException includes a retryable flag for Try-Again-Later closes.
- RoomConnectionScope adds retry/backoff for retryable connection errors, supports custom RoomClient factories, and exposes a retrying builder.
- Web runtime entrypoint injection is idempotent to avoid duplicate script loads.
- Shadcn chat widgets now allow cross-room file attachments/importing and sorted file browsing, with agent-aware input placeholders.
- Shadcn chat/event rendering filters completed tool-call noise, adds empty-state customization and visibility hooks, and refines empty states for transcript and voice views.

## [0.33.3]
- Stability

## [0.33.2]
- Stability

## [0.33.1]
- Stability

## [0.33.0]
- Stability

## [0.32.0]
- Stability

## [0.31.4]
- Stability

## [0.31.3]
- Stability

## [0.31.2]
- Stability

## [0.31.1]
- Stability

## [0.31.0]
- Stability

## [0.30.1]
- Stability

## [0.30.0]
- Breaking: tool invocation moved to toolkit-based `room.invoke` with `room.*` tool-call events and streaming tool-call chunks.
- Added containers and services clients to the Dart RoomClient, with container exec/log streaming and service list/restart support.
- Storage and database clients now support streaming upload/download and streaming query/insert/search with chunked inputs; Sync client uses streaming open/update.
- Dependency update: added `async ^2.13.0`.

## [0.29.4]
- Stability

## [0.29.3]
- Stability

## [0.29.2]
- Stability

## [0.29.1]
- Stability

## [0.29.0]
- Stability

## [0.28.16]
- Stability

## [0.28.15]
- Stability

## [0.28.14]
- Stability

## [0.28.13]
- Stability

## [0.28.12]
- Stability

## [0.28.11]
- Stability

## [0.28.10]
- Stability

## [0.28.9]
- Stability

## [0.28.8]
- Stability

## [0.28.7]
- Stability

## [0.28.6]
- Stability

## [0.28.5]
- Stability

## [0.28.4]
- Stability

## [0.28.3]
- Stability

## [0.28.2]
- Stability

## [0.28.1]
- Stability

## [0.28.0]
- BREAKING: ToolOutput was renamed to ToolCallOutput, ContentTool.execute now returns ToolCallOutput, and AgentsClient.toolCallResponseContents was removed.
- Tool-call streaming now uses ControlContent close status codes/messages with RoomServerException.statusCode; InvalidToolDataException signals validation failures and closes streams with status 1007.
- Flutter chat UI now reads thread status text/mode attributes, supports steerable threads (sends "steer" messages), and exposes cancel while processing.

## [0.28.0]
- Stability

## [0.27.2]
- Stability

## [0.27.1]
- Stability

## [0.27.0]
- Added `Route` support to the Dart client, including create/update/get/list/delete APIs for project and room routes.
- Added mailbox annotations to Dart mailbox models and mailbox create/update API payloads.
- Added endpoint/port annotation support in Dart service spec models for routing/request metadata round-tripping.
- Added secret-backed environment variable modeling in Dart service specs via `SecretValue` and `EnvironmentVariable.secret`.
- Added structured event and approval handling support in Flutter chat components, including thread status attribute integration.
- Added git credentials helper fallback to room secrets for username/password using configurable secret IDs.
- Breaking change: Dart `Mailbox` construction now requires `annotations`.

## [0.26.0]
- Stability

## [0.25.9]
- Stability

## [0.25.8]
- Stability

## [0.25.7]
- Stability

## [0.25.6]
- Stability

## [0.25.5]
- Stability

## [0.25.4]
- Stability

## [0.25.3]
- Stability

## [0.25.2]
- Stability

## [0.25.1]
- Stability

## [0.25.0]
- Added OAuth session management and a refreshable access token provider for Flutter auth; the Dart client now supports token providers.
- Dart client now URI-encodes path segments for account, room, and service endpoints.
- Added SQL query support in the Dart database client with TableRef and typed params.
- Added `published`/`public` port fields and `for_identity` support for secrets in the Dart room client.
- Flutter Shadcn file viewer adds a syntax-highlighted code editor preview; added `flutter_highlight` 0.7.0.

## [0.24.5]
- Stability

## [0.24.4]
- Stability

## [0.24.3]
- Stability

## [0.24.2]
- Stability

## [0.24.1]
- Stability

## [0.24.0]
- Breaking: removed `AgentsClient.ask` and `listAgents` from the Dart SDK.
- Breaking: `AgentCallContext` renamed to `TaskContext` for task runner/service APIs.
- Breaking: removed Luau `agents.ask`/`agents.askWithAttachment` and the AI code editor tab from Flutter widgets.

## [0.23.0]
- Breaking: create/update service from template APIs now accept YAML template strings instead of ServiceTemplateSpec, and a renderTemplate helper is added
- Added template-specific model support (agent templates and template environment variables) including token roles
- Added file storage mounts in container specs
- Added secrets listing in the room server client
- Project roles now include none
- Dependency updates: add collection ^1.19.1, source_span ^1.10.1, string_scanner ^1.4.1

## [0.22.2]
- Stability

## [0.22.1]
- Stability

## [0.22.0]
- Breaking: Livekit client removed from meshagent-dart and moved to meshagent-flutter with livekit_client ^2.4.0 and a Livekit protocol channel helper.
- Breaking: createService/updateService now return ServiceSpec objects; service template create/update APIs added for project and room services.
- Added room mailbox listing plus secret request/response APIs (request/provide/get/set/delete/delete-requested) with SecretRequestHandler support in RoomClient and Flutter RoomConnectionScope.
- Added meshagent_git_credentials helper for Git credential lookup via room secrets (crypto ^3.0.6).
- Dependency updates across SDK Flutter packages: shadcn_ui ^0.43.2 and super_clipboard ^0.9.1.

## [0.21.0]
- Add token-backed environment variables in service specs so Dart clients can inject participant tokens instead of static values.
- Expose `on_demand` and `writable_root_fs` flags on container specs to control per-request services and filesystem mutability.

## [0.20.6]
- Stability

## [0.20.5]
- Stability

## [0.20.4]
- Stability

## [0.20.3]
- Stability

## [0.20.2]
- Stability

## [0.20.1]
- Stability

## [0.20.0]
- Breaking: mailbox models now include a required `public` field in serialization/deserialization
- Mailbox create/update APIs accept a `public` flag (defaulting to false) and send it in requests
- Service template variables include optional `annotations` metadata
- External service specs allow an optional base URL
- Flutter shadcn chat widgets add message context menu actions (copy, save-as, delete) and folder-selection support in the file browser

## [0.19.5]
- Stability

## [0.19.4]
- Stability

## [0.19.3]
- Stability

## [0.19.2]
- Add boolean data type support in Dart schema types.
- Dart schema JSON now includes `nullable` and `metadata` for type round-tripping.
- BREAKING: MCP server config parsing now requires snake_case keys and no longer accepts camelCase fallbacks.

## [0.19.1]
- Add `host_port` support to the Dart room server client port specification JSON model (`host_port`) so clients can represent host-side port mappings

## [0.19.0]
- Add optional transcription support for voice calls, including sending a transcript path in the voice session request
- Add a localization toolkit with a “get local time” tool that returns current time and timezone
- Add dependency `flutter_timezone` ^5.0.1 (resolved to 5.0.1)

## [0.18.2]
- Stability

## [0.18.1]
- Stability

## [0.18.0]
- Added `ApiScope.tunnels` (with allowed `ports`) to participant tokens for tunnel authorization
- Added `writableRootFs` support to container run requests
- Fixed service mount-spec JSON parsing for `images`
- Service template commands now support variable formatting/substitution

## [0.17.1]
- Clarified the scheduled-task creation response shape in the Dart client documentation.

## [0.17.0]
- Added scheduled tasks API client support (models + create/update/list/delete helpers)
- Added `RequiredTable` requirement type and `installTable` helper to create tables, indexes, and optimize
- Added `replace` option for database index creation APIs (scalar/full-text/vector) to support idempotent index updates
- Breaking: removed `AgentDescription.requires` from Dart room client models/JSON serialization
- Updated Dart dependency: `http` to `^1.6.0`

## [0.16.0]
- Add optional `namespace` support across database client operations (list/inspect/create/drop/index/etc.) to target namespaced tables

## [0.15.0]
- Added a Dart client helper to query whether a user can create rooms for a given project.
- Added `tabs`/`tab` UI components (including initial tab selection, active styling, and visibility control) and expanded editing support to handle boolean properties.
- Added per-script Luau environments (optional `envIndex`) and per-function globals, with updated native/WASM bindings and APIs to support metatable/fenv operations.
- Updated the web Luau runtime asset hosting path to use versioned artifacts (`.../luau/0.15.0/`).

## [0.14.0]
- Breaking change: `AgentsClient.ask` now accepts optional attachment bytes and returns a `Response` (`TextChunk`/`JsonChunk`) instead of a raw `Map`
- Agent descriptions now surface `annotations` metadata for capability hints (e.g., attachment format)
- Breaking change: `MeshDocument.encode()` now returns raw JSON instead of base64-encoded JSON
- Luau/Flutter widgets can now create tar attachments from in-app file picks and pass them through `agents.ask`, plus expose a `LuauConsoleScope` for console output
- Improved Luau error/console reporting (script/line metadata) and added a `Uint8List` → Luau buffer convenience conversion

## [0.13.0]
- Added support for sending binary attachments when invoking agent tools from the Dart client API
- Breaking change: updated the Luau scripting surface from method-style calls and a `room` module to function-style calls and an `agents` module (e.g., `agents.ask`, `agents.invokeTool`, `log.info`)
- Improved Luau table support across native/FFI/web bindings (create/set/get operations) for richer interop with Dart maps and tables
- Improved Luau runtime documentation generation to list module functions distinctly from methods
- Added/expanded Luau unit tests covering table behaviors

## [0.12.0]
- Add `schema` and `initialJson` options to `SyncClient.open`, and include them in `room.connect` requests to support document bootstrapping on first connect
- Add `MeshDocument.encode()` to serialize schema + initial JSON for sharing/transport
- Add Luau `Buffer` and callback-function reference support across native (FFI) and web (WASM) runtimes, including safe copy-in/copy-out APIs
- Breaking change: Luau `ui:pickFiles` now uses a callback function and returns buffers rather than base64 strings
- Breaking change: Luau `room:ask` signature changed to accept arguments and a callback
- Add image widget support for setting image content from an in-memory buffer, plus small UI sizing/layout improvements
- Update `shadcn_ui` to `^0.42.0` across Flutter packages and add `image_picker` `^1.0.7` to enable media picking in the chat UI
- Add a minimal Flutter example app demonstrating room connection

## [0.11.0]
- Stability

## [0.10.1]
- Stability

## [0.10.0]
- Stability

## [0.9.3]
- Stability

## [0.9.2]
- Stability

## [0.9.1]
- Stability

## [0.9.0]
- Stability

## [0.8.4]
- Stability

## [0.8.3]
- Stability

## [0.8.2]
- Stability

## [0.8.1]
- Stability

## [0.8.0]
- Stability

## [0.7.1]
- Stability
