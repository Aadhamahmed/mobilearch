# Interactive Workflow Tour Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Provide an interactive, guided tutorial tour for the Commander (Role 3) in Military Archive to explain the full Wared & Sader workflow using `tutorial_coach_mark`.

**Architecture:** A dedicated `WorkflowTourService` manages `GlobalKey` references, targets, and tutorial state. A customized `TourTargetCard` provides military-grade aesthetic cards in Arabic with progress indicators, descriptions, and navigation buttons. Integration hooks in `MainPage` and `InboxToolbarBar` allow triggering the tour on demand.

**Tech Stack:** Flutter, GetX, `tutorial_coach_mark: ^1.3.3`, `shared_preferences`.

**Spec:** `docs/superpowers/specs/2026-09-19-workflow-tour-design.md`

## Global Constraints
- Target user role: Commander (Role 3).
- Language: Arabic (Right-to-Left styling, military archive terminology).
- Non-blocking and non-destructive: Tour can be dismissed or skipped anytime.
- State persistence: Stores `has_seen_workflow_tour` in `SharedPreferences`, but always permits re-running via UI buttons.

---

### Task 1: Add Dependency and Configure Environment

**Files:**
- Modify: `pubspec.yaml:60-65`

**Interfaces:**
- Produces: Package `tutorial_coach_mark` available for import.

- [ ] **Step 1: Add `tutorial_coach_mark: ^1.3.3` to `pubspec.yaml`**
Add under `dependencies:`:
```yaml
  tutorial_coach_mark: ^1.3.3
```

- [ ] **Step 2: Run `flutter pub get`**
Run: `flutter pub get`
Expected: Process exits with code 0.

- [ ] **Step 3: Commit**
```bash
git add pubspec.yaml pubspec.lock
git commit -m "chore: add tutorial_coach_mark dependency"
```

---

### Task 2: Create `TourTargetCard` Widget

**Files:**
- Create: `lib/view/widgets/tutorial/tour_target_card.dart`

**Interfaces:**
- Produces:
  `TourTargetCard({required int currentStep, required int totalSteps, required String title, required String description, required VoidCallback onNext, VoidCallback? onPrevious, VoidCallback? onSkip, bool isLast})`

- [ ] **Step 1: Write `TourTargetCard` implementation**
Create `lib/view/widgets/tutorial/tour_target_card.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class TourTargetCard extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final String title;
  final String description;
  final VoidCallback onNext;
  final VoidCallback? onPrevious;
  final VoidCallback? onSkip;
  final bool isLast;

  const TourTargetCard({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    required this.title,
    required this.description,
    required this.onNext,
    this.onPrevious,
    this.onSkip,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 320,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Step indicator badge & skip
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColor.secondaryColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'خطوة $currentStep من $totalSteps',
                  style: const TextStyle(
                    color: AppColor.primaryColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (onSkip != null)
                TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(40, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'تخطي',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Title
          Text(
            title,
            textDirection: TextDirection.rtl,
            style: const TextStyle(
              color: AppColor.primaryColor,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          // Description
          Text(
            description,
            textDirection: TextDirection.rtl,
            style: const TextStyle(
              color: Color(0xFF4A5568),
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          // Action Buttons
          Row(
            children: [
              if (onPrevious != null) ...[
                OutlinedButton(
                  onPressed: onPrevious,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColor.primaryColor,
                    side: const BorderSide(color: Color(0xFFCBD5E0)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  child: const Text('السابق', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: ElevatedButton(
                  onPressed: onNext,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  child: Text(
                    isLast ? 'تم الانتهاء' : 'التالي',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 2: Run `flutter analyze lib/view/widgets/tutorial/tour_target_card.dart`**
Expected: No issues found.

- [ ] **Step 3: Commit**
```bash
git add lib/view/widgets/tutorial/tour_target_card.dart
git commit -m "feat: add TourTargetCard widget for interactive tutorial"
```

---

### Task 3: Create `WorkflowTourService`

**Files:**
- Create: `lib/core/services/workflow_tour_service.dart`

**Interfaces:**
- Produces:
  `class WorkflowTourService extends GetxService`
  - `GlobalKey waredTreeKey`
  - `GlobalKey saderTreeKey`
  - `GlobalKey toolbarKey`
  - `GlobalKey tableKey`
  - `GlobalKey helpButtonKey`
  - `Future<void> showTour(BuildContext context, {bool force = true})`

- [ ] **Step 1: Write `WorkflowTourService`**
Create `lib/core/services/workflow_tour_service.dart` with targets for:
1. `waredTreeKey` (شجرة بريد الوارد)
2. `saderTreeKey` (شجرة بريد الصادر)
3. `toolbarKey` (شريط أدوات البحث والتصفية)
4. `tableKey` (جدول المكاتبات وحالتها)
5. `helpButtonKey` (زر الدليل والمساعدة الدائم)

Handle controller actions (`next()`, `previous()`, `skip()`).

- [ ] **Step 2: Run `flutter analyze lib/core/services/workflow_tour_service.dart`**
Expected: No issues found.

- [ ] **Step 3: Commit**
```bash
git add lib/core/services/workflow_tour_service.dart
git commit -m "feat: implement WorkflowTourService with tutorial_coach_mark"
```

---

### Task 4: Integrate Tour Keys and Triggers in UI

**Files:**
- Modify: `lib/view/screen/main_page.dart`
- Modify: `lib/view/widgets/mainpage/inbox_toolbar_controls.dart`
- Modify: `lib/view/screen/inbox_page_wared.dart`

**Interfaces:**
- Consumes: `WorkflowTourService` from GetX.
- Produces:
  - Tutorial item in Drawer of `MainPage`.
  - Help tour icon button in `InboxToolbarBar`.
  - Keys linked to Wared Tree, Sader Tree, Toolbar, and Table.

- [ ] **Step 1: Register and attach keys in `MainPage` and Drawer**
In `lib/view/screen/main_page.dart`:
- Initialize `WorkflowTourService` via `Get.put(WorkflowTourService())`.
- Wrap `DrawerWaredTree` with `KeyedSubtree(key: tourService.waredTreeKey, ...)`
- Wrap `DrawerSaderTree` with `KeyedSubtree(key: tourService.saderTreeKey, ...)`
- Add "الدليل التعليمي" `DrawerItem` in drawer items for Commander role (calling `tourService.showTour(context)`).

- [ ] **Step 2: Attach `toolbarKey`, `tableKey`, and `helpButtonKey` in `InboxToolbarBar` and `InboxPageWared`**
In `lib/view/widgets/mainpage/inbox_toolbar_controls.dart`:
- Add help button icon to trailing or actions.
- Wrap with `tourService.helpButtonKey`.
In `lib/view/screen/inbox_page_wared.dart`:
- Wrap toolbar with `tourService.toolbarKey`.
- Wrap data table / list with `tourService.tableKey`.

- [ ] **Step 3: Verify with `flutter analyze`**
Run: `flutter analyze` on modified files.
Expected: No issues found.

- [ ] **Step 4: Commit**
```bash
git add lib/view/screen/main_page.dart lib/view/widgets/mainpage/inbox_toolbar_controls.dart lib/view/screen/inbox_page_wared.dart
git commit -m "feat: integrate tutorial keys and trigger buttons into UI"
```

---

### Task 5: End-to-End Verification

**Files:**
- Run full codebase check.

- [ ] **Step 1: Run `flutter analyze` on all touched files**
Run: `flutter analyze lib/core/services/workflow_tour_service.dart lib/view/widgets/tutorial/tour_target_card.dart lib/view/screen/main_page.dart lib/view/widgets/mainpage/inbox_toolbar_controls.dart lib/view/screen/inbox_page_wared.dart`
Expected: No issues found.

- [ ] **Step 2: Verify git status and clean diff**
Run: `git status`
Expected: Working tree clean.
