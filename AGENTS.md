# AGENTS.md — Contexto de Engenharia & Estado Vivo (`appRoutine`)

> **Leia este arquivo primeiro** antes de planejar, auditar ou editar qualquer código no `appRoutine`. Este documento é a fonte de contexto exclusiva para agentes de IA (separada do `README.md` público do projeto).

---

## 1. O que é o `appRoutine`

O **`appRoutine`** é um aplicativo **Flutter (Android-first, offline-first)** para gerenciamento de **rotinas, hábitos e alarmes pontuais**, com foco em:

- **Pontualidade estrita no Android**: agendamento exato resistente ao *Doze Mode*, despertar em tela cheia (`AlarmRingingScreen`) e soneca.
- **Separação Alarme vs. Lembrete**:
  - **Alarme (`isAlarm: true`)**: foco no celular (tela cheia, alerta forte e soneca).
  - **Lembrete (`isAlarm: false`)**: notificação limpa pensada para espelhamento BLE em **smartwatches** (ex.: *Haylou Solar Neo*, respeitando limites rígidos de **30 caracteres no título** e **70 na mensagem** — `AppConstants`).
  - **Uso único (`isOneShot: true`)**: lembretes pontuais com autodeleção após disparo/visualização.
- **3 modalidades de rotina** (`RoutineType`): `recurring` (dias da semana `1..7`), `periodic` (intervalos em janela diária `windowStartHour..windowEndHour`) e `punctual` (data/hora únicas `punctualDate`).
- **Funcionalidades do app**:
  - **Home Proativa**: card "A Seguir", KPIs dinâmicas (progresso do dia, ofensiva/recorde, tempo de foco) e timeline interativa de hoje.
  - **Calendário Real**: grade mensal + tira semanal, heatmap de consistência (5 níveis), métricas mensais, tempo de foco diário, check-in retroativo (bloqueado no futuro), criação na data selecionada e reagendamento rápido.
  - **Ferramentas**: Timer Pomodoro & Cronômetro com presets, Calculadora de Ciclos de Sono, Relógio Tela Cheia e **10 Paletas de Cores** (`AppPalettes`, padrão `AMOLED Monocromático`).

---

## 2. O que está sendo feito agora (Estado Vivo)

> **Regra de atualização:** atualize este bloco ao iniciar ou concluir qualquer feature, fix ou onda de melhoria para manter o próximo agente sincronizado sem precisar re-escanear o repositório inteiro.

- **Versão atual:** `1.12.0+15` (`applicationId: dev.vinicius.approutine`)
- **Branch principal:** `master`
- **Entregas recentes concluídas na `master`:**
  - `PR #25` — **Calendário Real** (`feat(calendar)`): grade mensal/semanal, heatmap, agenda do dia, check-in retroativo, criação na data e reagendamento rápido.
  - `PR #26` — **Onda 1 de Estabilização** (`fix/onda-1-estabilizacao`): reatividade de check-ins na Home, fix de crash em `HabitHistorySheet` e `SleepCalculatorScreen`, controle dinâmico de `FLAG_KEEP_SCREEN_ON`/`showWhenLocked` em `MainActivity.kt` via `MethodChannel`, `SafeArea`/hit-box no `FloatingNavDock`, overflows e limpeza de copy.
  - `PR #27` — **Onda 2 — Engenharia, Segurança & Dados** (`chore/onda-2-engenharia-dados`): keystore desrastreada + assinatura via `key.properties`/Secrets (fallback debug), remoção de 7 deps mortas + R8/ProGuard válido + `applicationId = dev.vinicius.approutine`, CI com `pull_request` + `flutter analyze` + `flutter test`, escrita atômica (`.tmp` + `.bak` + `rename`) com lock por arquivo no `LocalStorageService`, `LocalRoutineRepository` singleton + IDs monotônicos sem colisão, streaks DST-safe e polimentos finais do Calendário.
  - `PR #28` — **Onda 3 — Core de Alarmes, Wearable & Periódicos** (`feature/onda-3-alarmes-wearable-periodicos`): som nativo `USAGE_ALARM` + vibração contínua + volume crescente real via `MainActivity.kt`, checagem real `USE_FULL_SCREEN_INTENT` (Android 14/15), canal de alarme v2 (`AudioAttributesUsage.alarm` + `FLAG_INSISTENT`), motor único `alarmClock` sem duplicidade, `onDidReceiveBackgroundNotificationResponse`, payload JSON com `snoozeCount` real e check-in idempotente, UI real de rotinas Periódicas, botão `"Adiar"` dinâmico na Home, Foreground Watcher pausável em background e teste do smartwatch no canal de Lembrete.
  - `PR #29` — **Onda 4 — Contraste WCAG, Ferramentas Resilientes & Auth** (`feature/onda-4-wcag-ferramentas-auth`): recalibração WCAG AA das 10 paletas + `AppTheme` (TimePicker AMOLED, botões, chips, SnackBar, navigation bar) com suíte matemática em `test/theme_contrast_test.dart`; Timer/Cronômetro resiliente a background em Riverpod (`timerStopwatchProvider`) + `zonedSchedule` em canal de Lembrete + foco parcial/flag + display isolado; Relógio Tela Cheia imersivo com wakelock próprio, paisagem e anti burn-in AMOLED; `LiveClockWidget` pausável; `TimeWheelPickerDialog` com `SafeArea`, escala de fonte e háptica; endurecimento de `AuthScreen`/`SupabaseService` e Sync marcado como Beta.
  - `PR #30` — **Amigos & Chat em Tempo Real** (`feature/social-amigos-chat`): conexões de amigos via `@username`/`friend_code`, chat 1-para-1 e grupos via `Supabase Realtime`, compartilhamento de rotinas em 1 toque, cutucadas (`nudge`) e exibição/sync de ofensiva (*streaks*).
- **Em andamento agora (branch `feature/calendarios-compartilhados`):**
  - **Objetivo:** Calendários Compartilhados Isolados (duplas e grupos) dentro da 3ª aba de `SocialHubScreen` + atalho no `ChatScreen`, com Supabase Realtime e conversão opcional para lembrete pessoal local.
  - **Concluído:** Keystore fixa PKCS#12 gerada fora do Git + 4 Secrets configurados no GitHub Actions; modelos, `SharedCalendarService`, telas (`CreateSharedCalendarScreen`, `SharedCalendarDetailScreen`), integração na 3ª aba e testes unitários.
  - **Pendente:** executar `_bmad-output/epic-shared-calendar/supabase_shared_calendar.sql` no Supabase Dashboard e validar o PR/CI.
- **Próximas Ondas planejadas:** todas as 4 Ondas da auditoria técnica (`app-audit-spec.md`) implementadas! Restam apenas itens de Backlog/V2 abaixo.
- **Backlog (decisão de produto pendente):**
  - **Sincronização em nuvem (`SupabaseSyncService`)**: mantida em backlog até revisão da real necessidade de sync multi-dispositivo (foco atual 100% offline-first).

### Template para atualizar este bloco
```markdown
- **Em andamento agora (branch `<tipo>/<slug>`):**
  - **Objetivo:** <resumo em 1 frase>
  - **Concluído:** <o que já foi implementado/revisado>
  - **Pendente:** <próximos passos ou validação no celular/CI>
  - **Bloqueios / Decisões em aberto:** <se houver>
```

---

## 3. Arquitetura Real & Mapa do Código

- **Stack:** Flutter (`stable`), Dart `>=3.2.0 <4.0.0`, `flutter_riverpod: ^2.5.1`, Android `minSdk = 24`, `targetSdk = 35`, `compileSdk = 36`, Java/Kotlin JVM 17.
- **Persistência:** **100% arquivos JSON atômicos** via `LocalStorageService` em `getApplicationDocumentsDirectory()` (`routines.json`, `habit_checkins.json`, `custom_categories.json`, `timer_presets.json`, `alarm_settings.json`, `theme_preference.json`, `daily_focus_time.json`). **Não usa Drift/SQLite nem `build_runner`.**
- **Android Nativo:** `MainActivity.kt` expõe `MethodChannel("com.example.app_routine/alarm_window")` (`enableAlarmScreenFlags` / `disableAlarmScreenFlags`) chamado somente por `AlarmRingingScreen`.

```text
lib/
├── main.dart                                # Boot, ProviderScope e appNavigatorKey
├── core/
│   ├── config/supabase_config.dart          # URL/Key via --dart-define
│   ├── constants/app_constants.dart         # Limites 30/70 chars e canais Android
│   ├── providers/auth_provider.dart         # Auth e estado de sync
│   ├── services/
│   │   ├── alarm_scheduler_service.dart     # AndroidAlarmManager
│   │   ├── local_storage_service.dart       # JSON atômico (.tmp + .bak + lock)
│   │   ├── notification_service.dart        # Canais Android, notificações e soneca
│   │   ├── permission_service.dart          # Checagem/solicitação de permissões
│   │   └── supabase_*_service.dart          # Cliente Supabase e sync (backlog)
│   └── theme/                               # AppPalettes (10 temas), AppTheme, ThemeProvider
└── features/routine/
    ├── domain/                              # Models puros + CalendarScheduleCalculator
    ├── data/routine_repository.dart         # Singleton LocalRoutineRepository
    └── presentation/
        ├── providers/                       # routine_provider.dart, calendar_provider.dart
        ├── screens/                         # 10 telas (Home, Calendar, Create, AlarmRinging,
        │                                    # Timer/Stopwatch, Sleep, Clock, Themes, Diagnostic, Auth)
        └── widgets/                         # Widgets da Home, Rotinas e widgets/calendar/*
test/                                        # calendar_test, home_page_test, routine_test,
                                             # full_screen_intent_test, widget_test
```

---

## 4. Regras de Ouro & Armadilhas Conhecidas

1. **Retrocompatibilidade de JSON:** nunca quebre `fromJson` para dados já gravados no celular; use parsing defensivo (`(num?)?.toInt()`, `DateTime.tryParse`, defaults seguros).
2. **Reatividade no Riverpod:** sempre chame `ref.watch(habitCheckinProvider)` antes de ler `ref.read(habitCheckinProvider.notifier)` dentro de `build()` (nunca `ref.watch(provider.notifier)` isolado).
3. **10 Paletas (`AppPaletteData`):** evite cores hardcoded; valide contraste em temas escuros (`AMOLED`, `Brasa & Ébano`, `Carmim & Pergaminho`) e claros (`Brisa Costeira`, `Névoa Glacial`).
4. **Limites do Smartwatch (`AppConstants`):** respeite `maxTitleLength = 30` e `maxBodyLength = 70` e evite emojis no `body` de lembretes.
5. **Segurança Android:** nunca commite `*.jks`, `*.keystore`, `android/key.properties` ou senhas.
6. **Lint (`analysis_options.yaml`):** `prefer_const_constructors: true`, `prefer_const_declarations: true`, `withValues(alpha: ...)` (sem `withOpacity`).
7. **Git:** branches `feature/<slug>`, `fix/<slug>`, `chore/<slug>` a partir de `master`; Conventional Commits em português.

---

## 5. Comandos & Gates de CI/CD

Workflow ativo: `.github/workflows/build-apk.yml` (`push` e `pull_request` em `master`/`main`).

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release
```

---

## 6. Specs & Planejamento (BMAD v7)

- **Configuração BMAD:** `_bmad/config.toml` e `_bmad/custom/config.user.toml`
- **Spec Mestra da Auditoria (Ondas 1–4):** `_bmad-output/audit-app-health/app-audit-spec.md`
- **Epics:** `_bmad-output/epic-calendar/`, `_bmad-output/epic-onda-1-estabilizacao/`, `_bmad-output/epic-onda-2-engenharia-dados/`
