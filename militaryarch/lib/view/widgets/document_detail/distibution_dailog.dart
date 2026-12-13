import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/model/branch_model.dart';
import 'package:newmsdcarcheive/model/officer_model.dart';
import 'document_action_dialog_style.dart';

class DistributionDialog extends StatefulWidget {
  final DocumentDetailsControllerWared? controller;
  final String?
      currentDistributionText; // Add current distribution text parameter

  const DistributionDialog(
      {super.key, this.controller, this.currentDistributionText});

  @override
  State<DistributionDialog> createState() => _DistributionDialogState();
}

class _DistributionDialogState extends State<DistributionDialog> {
  bool loading = true;
  late final DocumentDetailsControllerWared controller;
  late final ScrollController _scrollController;

  List<BranchModel> branchData = [];
  List<BranchModel> selectedBranches = [];

  List<BranchModel> filteredBranches = [];

  List<OfficerModel> officerData = [];
  List<OfficerModel> selectedOfficers = [];
  List<OfficerModel> filteredOfficers = [];

  int selectedTab = 1;
  bool _userSwitchedTab = false;
  TextEditingController searchController = TextEditingController();

  /// أي تعديل فعلي في الديالوج (فرع/ضابط/نوع) — بدونها متتناديش saveDistribution.
  bool _distributionDirty = false;

  void _markDistributionDirty() {
    _distributionDirty = true;
  }

  static const _asasyHeader = '__أساسى__:';
  static const _malomyaHeader = '__معلومية__:';
  static const _managerBriefingCode = '17744';

  bool _isManagerBriefingBranch(Map<String, String> branch) {
    final code = branch['branch_code'] ?? '';
    final name = branch['branch_name'] ?? '';
    return code == _managerBriefingCode || name.contains('إحاطة السيد المدير');
  }

  List<Map<String, String>> _dedupeManagerBriefing(
    List<Map<String, String>> briefing,
  ) {
    final seen = <String>{};
    final out = <Map<String, String>>[];
    for (final b in briefing) {
      final code = (b['branch_code'] ?? '').trim();
      final name = (b['branch_name'] ?? '').trim();
      final key = code.isNotEmpty ? 'c:$code' : 'n:$name';
      if (key == 'c:' || key == 'n:' || seen.contains(key)) continue;
      seen.add(key);
      out.add(b);
    }
    return out;
  }

  List<Map<String, String>> _briefingNewNotAlreadyIn(
    List<Map<String, String>> briefingNew,
    List<Map<String, String>> briefingBranches,
  ) {
    final existingCodes = briefingBranches
        .map((b) => (b['branch_code'] ?? '').trim())
        .where((c) => c.isNotEmpty)
        .toSet();
    final existingNames = briefingBranches
        .map((b) => (b['branch_name'] ?? '').trim())
        .where((n) => n.isNotEmpty)
        .toSet();
    return briefingNew.where((b) {
      final code = (b['branch_code'] ?? '').trim();
      final name = (b['branch_name'] ?? '').trim();
      if (code.isNotEmpty && existingCodes.contains(code)) return false;
      if (name.isNotEmpty && existingNames.contains(name)) return false;
      return true;
    }).toList();
  }

  bool _resultHasManagerBriefingText(List<String> resultParts) {
    for (final part in resultParts) {
      if (part.contains('إحاطة السيد المدير')) return true;
    }
    return false;
  }

  List<Map<String, String>> _extractManagerBriefing(
      List<Map<String, String>> asasy, List<Map<String, String>> malomya) {
    final briefing = _dedupeManagerBriefing([
      ...asasy.where(_isManagerBriefingBranch),
      ...malomya.where(_isManagerBriefingBranch),
    ]);
    asasy.removeWhere(_isManagerBriefingBranch);
    malomya.removeWhere(_isManagerBriefingBranch);
    return briefing;
  }

  void _appendManagerBriefingLines(
    List<String> resultParts,
    List<Map<String, String>> briefing, {
    bool bullets = false,
  }) {
    final unique = _dedupeManagerBriefing(briefing);
    if (unique.isEmpty) return;
    String lineFor(Map<String, String> branch) {
      final name = branch['branch_name'] ?? '';
      return bullets ? '• $name' : name;
    }

    if (!resultParts.contains(_asasyHeader) &&
        !resultParts.contains(_malomyaHeader)) {
      resultParts.add(_asasyHeader);
      resultParts.add(lineFor(unique.first));
      if (unique.length > 1) {
        resultParts.add(_malomyaHeader);
        resultParts.add(unique.skip(1).map(lineFor).join('\n'));
      }
      return;
    }
    if (!resultParts.contains(_malomyaHeader)) {
      resultParts.add(_malomyaHeader);
    }
    resultParts.add(unique.map(lineFor).join('\n'));
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();

    if (widget.controller != null) {
      controller = widget.controller!;
    } else {
      try {
        controller = Get.find<DocumentDetailsControllerWared>();
      } catch (e) {
        controller = Get.put(DocumentDetailsControllerWared());
      }
    }

    // الضابط العادي (غير المدير والنائب) يفتح له توزيع الضباط افتراضياً،
    // بينما المدير والنائب يفتح لهم الأفرع افتراضياً.
    selectedTab = controller.isRegularOfficer ? 0 : 1;

    getDistributionData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> getDistributionData() async {
    setState(() => loading = true);
    try {
      if (controller.managerLevel.value.isEmpty) {
        await controller.getManagerLevel();
      }
      if (!_userSwitchedTab) {
        selectedTab = controller.isRegularOfficer ? 0 : 1;
      }
      await controller.loadBranches();
      await controller.loadOfficers();
      await controller.loadDocumentDistributions();

      // Filter to show only main branches (isMainBranch == 1) for leadership, or all branches for regular officers
      branchData = controller.isRegularOfficer
          ? controller.branches.toList()
          : controller.branches
              .where((branch) => branch.isMainBranch == 1)
              .toList();
      selectedBranches = branchData.where((b) => b.isSelected).toList();

      filteredBranches = List.from(branchData);
      _sortFilteredBranches();

      officerData = controller.officers.toList();
      selectedOfficers = officerData.where((o) => o.isSelected).toList();
      filteredOfficers = List.from(officerData);

      // Force UI update to reflect the switch state
      setState(() {});
    } catch (e) {}
    setState(() => loading = false);

    // Parse current distribution text and pre-select matching branches
    // _parseAndSelectCurrentDistributions();
  }

  void _filterSearchResults(String query) {
    setState(() {
      if (selectedTab == 1) {
        filteredBranches = branchData
            .where((item) =>
                item.branchName.toLowerCase().contains(query.toLowerCase()))
            .toList();
        _sortFilteredBranches();
      } else {
        filteredOfficers = officerData
            .where((item) =>
                ("${item.rankName} ${item.officerName}")
                    .toLowerCase()
                    .contains(query.toLowerCase()) ||
                (item.branchName?.toLowerCase().contains(query.toLowerCase()) ??
                    false))
            .toList();
      }
    });
  }

  void _sortFilteredBranches() {
    filteredBranches.sort((a, b) {
      // إحاطة السيد المدير تبقى الأخيرة دائماً
      if (a.branchCode == "17744" && b.branchCode != "17744") return 1;
      if (a.branchCode != "17744" && b.branchCode == "17744") return -1;

      if (controller.isRegularOfficer) {
        // للضابط العادي: العناصر المقفولة (dimmed) فقط في الأعلى، أما الأفرع القابلة للتعديل
        // فتظل في نفس مكانها بدون القفز لأعلى عند التحديد أو الإلغاء.
        if (a.isDimmed && !b.isDimmed) return -1;
        if (!a.isDimmed && b.isDimmed) return 1;
        return 0;
      }

      // Make isFromManager == "1.0" always first
      if (a.isFromManager == "1.0" && b.isFromManager != "1.0") return -1;
      if (a.isFromManager != "1.0" && b.isFromManager == "1.0") return 1;

      // Then sort by selection status
      if (a.isSelected && !b.isSelected) return -1;
      if (!a.isSelected && b.isSelected) return 1;
      return 0;
    });
  }

  void _updateDataFromController() {
    setState(() {
      // Filter to show only main branches (isMainBranch == 1) for leadership, or all branches for regular officers
      branchData = controller.isRegularOfficer
          ? controller.branches.toList()
          : controller.branches
              .where((branch) => branch.isMainBranch == 1)
              .toList();
      selectedBranches = branchData.where((b) => b.isSelected).toList();

      filteredBranches = List.from(branchData);
      _sortFilteredBranches();

      officerData = controller.officers.toList();
      selectedOfficers = officerData.where((o) => o.isSelected).toList();
      filteredOfficers = List.from(officerData);

      _filterSearchResults(searchController.text);
    });
  }

  bool get hasSelection =>
      selectedBranches.isNotEmpty || selectedOfficers.isNotEmpty;

  // Function to handle dialog dismissal with same logic as close button
  Future<void> _handleDialogDismiss() async {
    // Get all selected branches BEFORE saving (to preserve UI state)
    List<BranchModel> allSelectedBranches =
        selectedBranches.where((branch) => branch.isMainBranch == 1).toList();

    print('🔍 [Dialog] Branches قبل الحفظ: ${allSelectedBranches.length}');
    for (var branch in allSelectedBranches) {
      print(
          '   • ${branch.branchName} (is_from_manager=${branch.isFromManager}, is_from_deputy=${branch.isFromDeputy})');
    }

    if (_distributionDirty) {
      await controller.saveDistribution();
      await controller.refreshSourceInbox();
    } else {
      print(
        '🔍 [Dialog] تخطي saveDistribution — لا تعديل فعلي (dirty=false)',
      );
    }

    if (controller.isRegularOfficer) {
      Navigator.pop(context, null);
      return;
    }
    // Don't reload immediately - let the save finish first
    // await getDistributionData();

    // Apply the same logic as close button when dismissing
    if (hasSelection) {
      List<Map<String, String>> asasySelectedBranches = [];
      List<Map<String, String>> malomyaSelectedBranches = [];

      List<Map<String, String>> newDistributions = [];

      var currentDoc =
          controller.documents[controller.currentDocumentIndex.value];
      var managerLevel = controller.managerLevel.value;

      // فصل التوزيعات الجديدة بناءً على المستخدم والمكاتبة
      if (managerLevel == "1") {
        // المدير فاتح
        bool docFromDeputy =
            (currentDoc.fromDeputy == "1" || currentDoc.fromDeputy == "1.0");
        bool docFromManager =
            (currentDoc.fromManager == "1" || currentDoc.fromManager == "1.0");

        if (docFromDeputy) {
          // مكاتبة من النائب → فصل التوزيعات الجديدة (is_from_deputy = 0)
          for (var branch in allSelectedBranches) {
            bool isOriginalFromDeputy =
                (branch.isFromDeputy == "1" || branch.isFromDeputy == "1.0");
            if (!isOriginalFromDeputy) {
              newDistributions.add({
                'branch_code': branch.branchCode,
                'branch_name': branch.branchName,
                'distribution_type': branch.distributionType.toString(),
              });
            }
          }
          allSelectedBranches.removeWhere((branch) =>
              branch.isFromDeputy != "1" && branch.isFromDeputy != "1.0");
        } else if (docFromManager) {
          // مكاتبة من المدير نفسه → ما نفصلش، كلهم حمر عادي
          print('   ℹ️ مكاتبة من المدير - كل التوزيعات تُعرض بالأحمر بدون فصل');
          // لا نفعل شيء - نترك allSelectedBranches كما هي
        }
      } else if (managerLevel == "2") {
        // النائب فاتح
        bool docFromManager =
            (currentDoc.fromManager == "1" || currentDoc.fromManager == "1.0");
        bool docFromDeputy =
            (currentDoc.fromDeputy == "1" || currentDoc.fromDeputy == "1.0");

        if (docFromManager) {
          // مكاتبة من المدير → فصل التوزيعات الجديدة (is_from_manager = 0)
          for (var branch in allSelectedBranches) {
            bool isOriginalFromManager =
                (branch.isFromManager == "1" || branch.isFromManager == "1.0");
            if (!isOriginalFromManager) {
              newDistributions.add({
                'branch_code': branch.branchCode,
                'branch_name': branch.branchName,
                'distribution_type': branch.distributionType.toString(),
              });
            }
          }
          allSelectedBranches.removeWhere((branch) =>
              branch.isFromManager != "1" && branch.isFromManager != "1.0");
        } else if (docFromDeputy) {
          // مكاتبة من النائب → فصل التوزيعات الجديدة (is_from_deputy = 0)
          print('   ℹ️ مكاتبة من النائب - فصل التوزيعات الجديدة');
          for (var branch in allSelectedBranches) {
            bool isOriginalFromDeputy =
                (branch.isFromDeputy == "1" || branch.isFromDeputy == "1.0");
            if (!isOriginalFromDeputy) {
              newDistributions.add({
                'branch_code': branch.branchCode,
                'branch_name': branch.branchName,
                'distribution_type': branch.distributionType.toString(),
              });
            }
          }
          allSelectedBranches.removeWhere((branch) =>
              branch.isFromDeputy != "1" && branch.isFromDeputy != "1.0");
        }
      }

      // شيل مجموعة المدير (17744) لو المدير فاتح — النائب يسيبها
      if (managerLevel == "1") {
        allSelectedBranches
            .removeWhere((branch) => branch.branchCode == "17744");
        newDistributions
            .removeWhere((branch) => branch['branch_code'] == "17744");
      }

      // شيل مجموعة نائب المدير (17745) لو المدير فاتح
      if (managerLevel == "1") {
        allSelectedBranches
            .removeWhere((branch) => branch.branchCode == "17745");
        newDistributions
            .removeWhere((branch) => branch['branch_code'] == "17745");
      }

      for (var branch in allSelectedBranches) {
        //اساسي
        if (branch.distributionType == 1) {
          asasySelectedBranches.add({
            'branch_code': branch.branchCode,
            'branch_name': branch.branchName,
          });
        }

        if (branch.distributionType == 0) {
          malomyaSelectedBranches.add({
            'branch_code': branch.branchCode,
            'branch_name': branch.branchName,
          });
        }
      }

      asasySelectedBranches
          .sort((a, b) => a['branch_code']!.compareTo(b['branch_code']!));

      malomyaSelectedBranches
          .sort((a, b) => a['branch_code']!.compareTo(b['branch_code']!));

      final briefingBranches = _extractManagerBriefing(
          asasySelectedBranches, malomyaSelectedBranches);
      final briefingNew = _dedupeManagerBriefing(
        _briefingNewNotAlreadyIn(
          newDistributions.where(_isManagerBriefingBranch).toList(),
          briefingBranches,
        ),
      );
      newDistributions.removeWhere(_isManagerBriefingBranch);

      // Build the result string
      List<String> resultParts = [];

      if (allSelectedBranches.isNotEmpty ||
          newDistributions.isNotEmpty ||
          briefingBranches.isNotEmpty ||
          briefingNew.isNotEmpty) {
        // Only show headers if there are original distributions
        if (allSelectedBranches.isNotEmpty) {
          // Show first branch under الأساسية with underline marker
          if (asasySelectedBranches.isNotEmpty ||
              malomyaSelectedBranches.isNotEmpty) {
            resultParts.add(_asasyHeader);
          }
          if (asasySelectedBranches.isEmpty &&
              malomyaSelectedBranches.isNotEmpty) {
            resultParts.add(malomyaSelectedBranches.first['branch_name']!);
          } else if (asasySelectedBranches.isNotEmpty) {
            resultParts.add(asasySelectedBranches.first['branch_name']!);
          }

          // حساب عدد التوزيعات التي ستظهر تحت معلومية
          List<Map<String, String>> malomyaToShow = [];

          if (asasySelectedBranches.length > 1) {
            malomyaToShow = List.from(malomyaSelectedBranches);
            malomyaToShow.addAll(asasySelectedBranches.sublist(1));
            malomyaToShow
                .sort((a, b) => a['branch_code']!.compareTo(b['branch_code']!));
          } else if (malomyaSelectedBranches.isNotEmpty &&
              asasySelectedBranches.isNotEmpty) {
            malomyaToShow = List.from(malomyaSelectedBranches);
          } else if (malomyaSelectedBranches.isNotEmpty &&
              asasySelectedBranches.isEmpty) {
            malomyaToShow = malomyaSelectedBranches.skip(1).toList();
          }

          // إظهار قسم المعلومية إذا كان هناك توزيعات معلومية أو توزيعات جديدة
          if (malomyaToShow.isNotEmpty || newDistributions.isNotEmpty) {
            resultParts.add(_malomyaHeader);

            if (malomyaToShow.isNotEmpty) {
              resultParts.add(malomyaToShow
                  .map((branch) => branch['branch_name'])
                  .join('\n'));
            }

            if (newDistributions.isNotEmpty) {
              resultParts.add(newDistributions
                  .map((branch) => '• ${branch['branch_name']}')
                  .join('\n'));
            }
          }
        } else if (newDistributions.isNotEmpty) {
          List<Map<String, String>> newAsasy = [];
          List<Map<String, String>> newMalomya = [];

          for (var branch in newDistributions) {
            int distType =
                int.tryParse(branch['distribution_type'] ?? '0') ?? 0;
            if (distType == 1) {
              newAsasy.add(branch);
            } else {
              newMalomya.add(branch);
            }
          }

          if (newAsasy.isNotEmpty) {
            resultParts.add(_asasyHeader);
            resultParts.add('• ${newAsasy.first['branch_name']!}');

            if (newAsasy.length > 1) {
              if (newMalomya.isEmpty) {
                resultParts.add(_malomyaHeader);
              }
              resultParts.add(newAsasy
                  .skip(1)
                  .map((branch) => '• ${branch['branch_name']!}')
                  .join('\n'));
            }
          } else if (newMalomya.isNotEmpty) {
            resultParts.add(_asasyHeader);
            resultParts.add('• ${newMalomya.first['branch_name']!}');
            newMalomya = newMalomya.skip(1).toList();
          }

          if (newMalomya.isNotEmpty) {
            if (!resultParts.contains(_malomyaHeader)) {
              resultParts.add(_malomyaHeader);
            }
            resultParts.add(newMalomya
                .map((branch) => '• ${branch['branch_name']!}')
                .join('\n'));
          }
        }

        _appendManagerBriefingLines(resultParts, briefingBranches);
        _appendManagerBriefingLines(resultParts, briefingNew, bullets: true);

        // سطر isComm فقط لو الإحاطة مش موجودة أصلًا من فرع 17744
        if (selectedOfficers.any((o) => o.isComm == 1) &&
            controller.documents[controller.currentDocumentIndex.value]
                    .fromManager !=
                "1.0" &&
            !_resultHasManagerBriefingText(resultParts)) {
          resultParts.add('**إحاطة السيد المدير**');
        }
      }

      final String result = resultParts.join('\n');

      print('═══════════════════════════════════════════════════════');
      print('📝 [DistributionDialog] النص المبني:');
      print('---------------------------------------------------');
      print(result);
      print('---------------------------------------------------');
      print('   - التوزيعات الأصلية: ${allSelectedBranches.length}');
      print('   - التوزيعات الجديدة (•): ${newDistributions.length}');
      print('═══════════════════════════════════════════════════════');

      Navigator.pop(context, result);
    } else {
      // No selections, just close without returning anything
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = DocumentActionDialogStyle.of(context);

    return WillPopScope(
      onWillPop: () async {
        await _handleDialogDismiss();
        return false; // Prevent default pop behavior since we handle it manually
      },
      child: Dialog(
        backgroundColor: style.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          width: Get.width * 0.8,
          height: Get.height * 0.85,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: style.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('التوزيعات',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: style.primaryText)),
                  IconButton(
                    icon: Icon(Icons.close, color: style.secondaryText),
                    onPressed: () async {
                      await _handleDialogDismiss();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Search bar
              TextField(
                controller: searchController,
                onChanged: _filterSearchResults,
                style: TextStyle(color: style.primaryText),
                decoration: style.searchDecoration(hint: 'ابحث...'),
              ),
              const SizedBox(height: 16),
              // Vertical tabs layout
              Expanded(
                child: Row(
                  children: [
                    // Vertical tabs on the left
                    Column(
                      children: [
                        // Branches tab
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _userSwitchedTab = true;
                              selectedTab = 1;
                              _filterSearchResults(searchController.text);
                            }),
                            child: Container(
                              width: 100,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: selectedTab == 1
                                      ? const Color(0xff0D91E8)
                                      : const Color(0xff0D91E8),
                                  width: 1,
                                ),
                                color: selectedTab == 1
                                    ? style.accent
                                    : style.surface,
                                borderRadius: const BorderRadius.only(
                                  topRight: Radius.circular(10),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Image.asset(
                                    selectedTab == 1
                                        ? 'assets/icons/branch_icon_white.png'
                                        : 'assets/icons/branch_icon_blue.png',
                                    height: 40,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'الأفرع',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: selectedTab == 1
                                          ? Colors.white
                                          : const Color(0xff0D91E8),
                                    ),
                                  ),
                                  // Text(
                                  //   '(${selectedBranches.length}/${branchData.where((b) => b.isMainBranch == 1).length})',
                                  //   style: TextStyle(
                                  //     fontSize: 12,
                                  //     fontWeight: FontWeight.bold,
                                  //     color: selectedTab == 1
                                  //         ? Colors.white
                                  //         : const Color(0xff0D91E8),
                                  //   ),
                                  // ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Officers tab
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _userSwitchedTab = true;
                              selectedTab = 0;
                              _filterSearchResults(searchController.text);
                            }),
                            child: Container(
                              width: 100,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: selectedTab == 0
                                      ? const Color(0xff0D91E8)
                                      : const Color(0xff0D91E8),
                                  width: 1,
                                ),
                                color: selectedTab == 0
                                    ? style.accent
                                    : style.surface,
                                borderRadius: const BorderRadius.only(
                                  bottomRight: Radius.circular(10),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Image.asset(
                                    selectedTab == 0
                                        ? 'assets/icons/officer_icon.png'
                                        : 'assets/icons/officer_icon_outlined.png',
                                    height: 40,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'الضباط',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: selectedTab == 0
                                          ? Colors.white
                                          : const Color(0xff0D91E8),
                                    ),
                                  ),
                                  // Text(
                                  //   '(${selectedOfficers.length}/${officerData.length})',
                                  //   style: TextStyle(
                                  //     fontSize: 12,
                                  //     fontWeight: FontWeight.bold,
                                  //     color: selectedTab == 0
                                  //         ? Colors.white
                                  //         : const Color(0xff0D91E8),
                                  //   ),
                                  // ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Data list on the right
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(left: 20),
                        child: loading
                            ? const Center(child: CircularProgressIndicator())
                            : ListView.builder(
                                controller: _scrollController,
                                itemCount: selectedTab == 1
                                    ? (controller.isRegularOfficer
                                        ? filteredBranches.length
                                        : filteredBranches
                                            .where((b) => b.isMainBranch == 1)
                                            .length)
                                    : filteredOfficers.length,
                                itemBuilder: (context, index) {
                                  if (selectedTab == 1) {
                                    final item = (controller.isRegularOfficer
                                        ? filteredBranches
                                        : filteredBranches
                                            .where((b) => b.isMainBranch == 1)
                                            .toList())[index];
                                    final bool isItemDimmed =
                                        controller.isRegularOfficer && item.isDimmed;
                                    //branches
                                    return Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () async {
                                              if (isItemDimmed) return;
                                              // النائب لا يستطيع تعديل توزيعات المدير
                                              bool isFromManager =
                                                  (item.isFromManager == "1" ||
                                                      item.isFromManager ==
                                                          "1.0");
                                              bool isDeputy = controller
                                                      .managerLevel.value ==
                                                  "2";

                                              if (isDeputy && isFromManager) {
                                                // النائب يحاول تعديل توزيعة من المدير → منع
                                                return;
                                              }

                                              controller
                                                  .toggleBranchSelection(item);
                                              _markDistributionDirty();
                                              await Future.delayed(
                                                  const Duration(
                                                      milliseconds: 10));
                                              _updateDataFromController();
                                            },
                                            child: Container(
                                              width: Get.width * 0.6,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 10),
                                              decoration: BoxDecoration(
                                                border: Border(
                                                    bottom: BorderSide(
                                                        color:
                                                            style.borderColor)),
                                              ),
                                              child: Row(
                                                children: [
                                                  Checkbox(
                                                    value: item.isSelected,
                                                    activeColor: () {
                                                      if (isItemDimmed) {
                                                        return Colors.grey.shade400;
                                                      }
                                                      bool isFromManager =
                                                          (item.isFromManager ==
                                                                  "1" ||
                                                              item.isFromManager ==
                                                                  "1.0");
                                                      bool isFromDeputy =
                                                          (item.isFromDeputy ==
                                                                  "1" ||
                                                              item.isFromDeputy ==
                                                                  "1.0");

                                                      if (isFromManager ||
                                                          isFromDeputy) {
                                                        var currentDoc = controller
                                                                .documents[
                                                            controller
                                                                .currentDocumentIndex
                                                                .value];
                                                        if (controller
                                                                .managerLevel
                                                                .value ==
                                                            "1") {
                                                          // مدير → توزيعات من نائب خضراء
                                                          if (currentDoc
                                                                      .fromDeputy ==
                                                                  "1" ||
                                                              currentDoc
                                                                      .fromDeputy ==
                                                                  "1.0") {
                                                            return AppColor.pdfBurnGreen;
                                                          }
                                                        } else if (controller
                                                                .managerLevel
                                                                .value ==
                                                            "2") {
                                                          // نائب → توزيعات من مدير حمراء
                                                          if (currentDoc
                                                                      .fromManager ==
                                                                  "1" ||
                                                              currentDoc
                                                                      .fromManager ==
                                                                  "1.0") {
                                                            return const Color
                                                                .fromARGB(
                                                                255, 235, 0, 0);
                                                          }
                                                        }
                                                      }
                                                      return const Color(
                                                          0xff0D91E8);
                                                    }(),
                                                    onChanged: isItemDimmed
                                                        ? null
                                                        : (val) async {
                                                      // النائب لا يستطيع تعديل توزيعات المدير
                                                      bool isFromManager =
                                                          (item.isFromManager ==
                                                                  "1" ||
                                                              item.isFromManager ==
                                                                  "1.0");
                                                      bool isDeputy = controller
                                                              .managerLevel
                                                              .value ==
                                                          "2";

                                                      if (isDeputy &&
                                                          isFromManager) {
                                                        // النائب يحاول تعديل توزيعة من المدير → منع
                                                        return;
                                                      }

                                                      controller
                                                          .toggleBranchSelection(
                                                              item);
                                                      _markDistributionDirty();
                                                      await Future.delayed(
                                                          const Duration(
                                                              milliseconds:
                                                                  10));
                                                      _updateDataFromController();
                                                    },
                                                  ),
                                                  Expanded(
                                                    child: Text(
                                                      item.branchName
                                                          .toString(),
                                                      textAlign:
                                                          TextAlign.right,
                                                      style: TextStyle(
                                                        color: () {
                                                          if (isItemDimmed) {
                                                            return style.primaryText.withOpacity(0.45);
                                                          }
                                                          bool isFromManager =
                                                              (item.isFromManager ==
                                                                      "1" ||
                                                                  item.isFromManager ==
                                                                      "1.0");
                                                          bool isFromDeputy =
                                                              (item.isFromDeputy ==
                                                                      "1" ||
                                                                  item.isFromDeputy ==
                                                                      "1.0");

                                                          if (isFromManager ||
                                                              isFromDeputy) {
                                                            var currentDoc = controller
                                                                    .documents[
                                                                controller
                                                                    .currentDocumentIndex
                                                                    .value];
                                                            if (controller
                                                                    .managerLevel
                                                                    .value ==
                                                                "1") {
                                                              // مدير → توزيعات من نائب خضراء
                                                              if (currentDoc
                                                                          .fromDeputy ==
                                                                      "1" ||
                                                                  currentDoc
                                                                          .fromDeputy ==
                                                                      "1.0") {
                                                                return Colors
                                                                    .green;
                                                              }
                                                            } else if (controller
                                                                    .managerLevel
                                                                    .value ==
                                                                "2") {
                                                              // نائب → توزيعات من مدير حمراء
                                                              if (currentDoc
                                                                          .fromManager ==
                                                                      "1" ||
                                                                  currentDoc
                                                                          .fromManager ==
                                                                      "1.0") {
                                                                return Colors
                                                                    .red;
                                                              }
                                                            }
                                                          }
                                                          return style.primaryText;
                                                        }(),
                                                        fontSize: 16,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                  ),
                                                  // Add distribution type buttons
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (item.isSelected &&
                                            item.branchCode != "17744")
                                          SizedBox(
                                            width: Get.width * 0.20,
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () async {
                                                      if (isItemDimmed) return;
                                                      // النائب لا يستطيع تعديل توزيعات المدير
                                                      bool isFromManager =
                                                          (item.isFromManager ==
                                                                  "1" ||
                                                              item.isFromManager ==
                                                                  "1.0");
                                                      bool isDeputy = controller
                                                              .managerLevel
                                                              .value ==
                                                          "2";

                                                      if (isDeputy &&
                                                          isFromManager) {
                                                        // النائب يحاول تعديل توزيعة من المدير → منع
                                                        return;
                                                      }

                                                      if (item.isSelected &&
                                                          item.distributionType !=
                                                              1) {
                                                        controller
                                                            .updateDistributionType(
                                                                item, 1);
                                                        _markDistributionDirty();
                                                        await Future.delayed(
                                                            const Duration(
                                                                milliseconds:
                                                                    10));
                                                        _updateDataFromController();
                                                      }
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 5,
                                                          horizontal: 3),
                                                      decoration: BoxDecoration(
                                                        color: () {
                                                          if (isItemDimmed) {
                                                            return item.distributionType == 1
                                                                ? Colors.grey.shade400
                                                                : style.surface;
                                                          }
                                                          bool isFromManager =
                                                              (item.isFromManager ==
                                                                      "1" ||
                                                                  item.isFromManager ==
                                                                      "1.0");
                                                          bool isDeputy =
                                                              controller
                                                                      .managerLevel
                                                                      .value ==
                                                                  "2";

                                                          // إذا النائب فاتح توزيعة من المدير → أحمر
                                                          if (isDeputy &&
                                                              isFromManager &&
                                                              item.distributionType ==
                                                                  1) {
                                                            return Colors.red;
                                                          }

                                                          // اللون الطبيعي
                                                          return item.distributionType ==
                                                                  1
                                                              ? const Color(
                                                                  0xFF195A8C)
                                                              : style.surface;
                                                        }(),
                                                        borderRadius:
                                                            const BorderRadius
                                                                .horizontal(
                                                                right: Radius
                                                                    .circular(
                                                                        20)),
                                                        border: Border.all(
                                                          color:
                                                              style.borderColor,
                                                          width: 1,
                                                        ),
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      child: Text(
                                                        "أساسي",
                                                        style: TextStyle(
                                                          color: isItemDimmed
                                                              ? (item.distributionType == 1
                                                                  ? Colors.white
                                                                  : Colors.grey.shade400)
                                                              : (item.distributionType == 1
                                                                  ? Colors.white
                                                                  : style.secondaryText),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              item.distributionType ==
                                                                      1
                                                                  ? FontWeight
                                                                      .bold
                                                                  : FontWeight
                                                                      .normal,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () async {
                                                      if (isItemDimmed) return;
                                                      // النائب لا يستطيع تعديل توزيعات المدير
                                                      bool isFromManager =
                                                          (item.isFromManager ==
                                                                  "1" ||
                                                              item.isFromManager ==
                                                                  "1.0");
                                                      bool isDeputy = controller
                                                              .managerLevel
                                                              .value ==
                                                          "2";

                                                      if (isDeputy &&
                                                          isFromManager) {
                                                        // النائب يحاول تعديل توزيعة من المدير → منع
                                                        return;
                                                      }

                                                      if (item.isSelected &&
                                                          item.distributionType !=
                                                              0) {
                                                        controller
                                                            .updateDistributionType(
                                                                item, 0);
                                                        _markDistributionDirty();
                                                        await Future.delayed(
                                                            const Duration(
                                                                milliseconds:
                                                                    10));
                                                        _updateDataFromController();
                                                      }
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 5,
                                                          horizontal: 3),
                                                      decoration: BoxDecoration(
                                                        color: () {
                                                          if (isItemDimmed) {
                                                            return item.distributionType == 0
                                                                ? Colors.grey.shade400
                                                                : style.surface;
                                                          }
                                                          bool isFromManager =
                                                              (item.isFromManager ==
                                                                      "1" ||
                                                                  item.isFromManager ==
                                                                      "1.0");
                                                          bool isDeputy =
                                                              controller
                                                                      .managerLevel
                                                                      .value ==
                                                                  "2";

                                                          // إذا النائب فاتح توزيعة من المدير → أحمر
                                                          if (isDeputy &&
                                                              isFromManager &&
                                                              item.distributionType ==
                                                                  0) {
                                                            return Colors.red;
                                                          }

                                                          // اللون الطبيعي
                                                          return item.distributionType ==
                                                                  0
                                                              ? const Color(
                                                                  0xFF195A8C)
                                                              : style.surface;
                                                        }(),
                                                        borderRadius:
                                                            const BorderRadius
                                                                .horizontal(
                                                                left: Radius
                                                                    .circular(
                                                                        20)),
                                                        border: Border.all(
                                                          color:
                                                              style.borderColor,
                                                          width: 1,
                                                        ),
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      child: Text(
                                                        "معلومية",
                                                        style: TextStyle(
                                                          color: isItemDimmed
                                                              ? (item.distributionType == 0
                                                                  ? Colors.white
                                                                  : Colors.grey.shade400)
                                                              : (item.distributionType == 0
                                                                  ? Colors.white
                                                                  : style.secondaryText),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              item.distributionType ==
                                                                      0
                                                                  ? FontWeight
                                                                      .bold
                                                                  : FontWeight
                                                                      .normal,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    );
                                  } else {
                                    final item = filteredOfficers[index];
                                    final bool isItemDimmed =
                                        controller.isRegularOfficer && item.isDimmed;
                                    return Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () async {
                                              if (isItemDimmed) return;
                                              // النائب لا يستطيع تعديل توزيعات المدير
                                              bool isFromManager =
                                                  (item.isFromManager == "1" ||
                                                      item.isFromManager == "1.0");
                                              bool isDeputy =
                                                  controller.managerLevel.value ==
                                                      "2";

                                              if (isDeputy && isFromManager) {
                                                // النائب يحاول تعديل توزيعة من المدير → منع
                                                return;
                                              }

                                              controller.toggleOfficerSelection(item);
                                              _markDistributionDirty();
                                              await Future.delayed(
                                                  const Duration(milliseconds: 10));
                                              _updateDataFromController();
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 16, vertical: 10),
                                              decoration: BoxDecoration(
                                                border: Border(
                                                    bottom: BorderSide(
                                                        color: style.borderColor)),
                                              ),
                                              child: Row(
                                                textDirection: TextDirection.rtl,
                                                children: [
                                                  Checkbox(
                                                      value: item.isSelected,
                                                      activeColor: () {
                                                        if (isItemDimmed) {
                                                          return Colors.grey.shade400;
                                                        }
                                                        bool isFromManager =
                                                            (item.isFromManager ==
                                                                    "1" ||
                                                                item.isFromManager ==
                                                                    "1.0");
                                                        bool isFromDeputy =
                                                            (item.isFromDeputy ==
                                                                    "1" ||
                                                                item.isFromDeputy ==
                                                                    "1.0");

                                                        if (isFromManager ||
                                                            isFromDeputy) {
                                                          var currentDoc = controller
                                                                  .documents[
                                                              controller
                                                                  .currentDocumentIndex
                                                                  .value];
                                                          if (controller.managerLevel
                                                                  .value ==
                                                              "1") {
                                                            // مدير → توزيعات من نائب خضراء
                                                            if (currentDoc
                                                                        .fromDeputy ==
                                                                    "1" ||
                                                                currentDoc
                                                                        .fromDeputy ==
                                                                    "1.0") {
                                                              return AppColor.pdfBurnGreen;
                                                            }
                                                          } else if (controller
                                                                  .managerLevel
                                                                  .value ==
                                                              "2") {
                                                            // نائب → توزيعات من مدير حمراء
                                                            if (currentDoc
                                                                        .fromManager ==
                                                                    "1" ||
                                                                currentDoc
                                                                        .fromManager ==
                                                                    "1.0") {
                                                              return const Color
                                                                  .fromARGB(
                                                                  255, 235, 0, 0);
                                                            }
                                                          }
                                                        }
                                                        return const Color(
                                                            0xff0D91E8);
                                                      }(),
                                                      onChanged: isItemDimmed
                                                          ? null
                                                          : (val) async {
                                                        // النائب لا يستطيع تعديل توزيعات المدير
                                                        bool isFromManager =
                                                            (item.isFromManager ==
                                                                    "1" ||
                                                                item.isFromManager ==
                                                                    "1.0");
                                                        bool isDeputy = controller
                                                                .managerLevel.value ==
                                                            "2";

                                                        if (isDeputy &&
                                                            isFromManager) {
                                                          // النائب يحاول تعديل توزيعة من المدير → منع
                                                          return;
                                                        }

                                                        controller
                                                            .toggleOfficerSelection(
                                                                item);
                                                        _markDistributionDirty();
                                                        await Future.delayed(
                                                            const Duration(
                                                                milliseconds: 10));
                                                        _updateDataFromController();
                                                      }),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment.start,
                                                      children: [
                                                        Directionality(
                                                          textDirection:
                                                              TextDirection.rtl,
                                                          child: Text(
                                                            item.rankName.isNotEmpty
                                                                ? '${item.rankName} / ${item.officerName}'
                                                                : item.officerName,
                                                            textAlign:
                                                                TextAlign.right,
                                                            style: TextStyle(
                                                              fontSize: 16,
                                                              fontWeight:
                                                                  FontWeight.w500,
                                                              color: () {
                                                                if (isItemDimmed) {
                                                                  return style.primaryText.withOpacity(0.45);
                                                                }
                                                                bool isFromManager =
                                                                    (item.isFromManager ==
                                                                            "1" ||
                                                                        item.isFromManager ==
                                                                            "1.0");
                                                                bool isFromDeputy =
                                                                    (item.isFromDeputy ==
                                                                            "1" ||
                                                                        item.isFromDeputy ==
                                                                            "1.0");

                                                                if (isFromManager ||
                                                                    isFromDeputy) {
                                                                  var currentDoc = controller
                                                                          .documents[
                                                                      controller
                                                                          .currentDocumentIndex
                                                                          .value];
                                                                  if (controller
                                                                          .managerLevel
                                                                          .value ==
                                                                      "1") {
                                                                    if (currentDoc
                                                                                .fromDeputy ==
                                                                            "1" ||
                                                                        currentDoc
                                                                                .fromDeputy ==
                                                                            "1.0") {
                                                                      return Colors
                                                                          .green;
                                                                    }
                                                                  } else if (controller
                                                                          .managerLevel
                                                                          .value ==
                                                                      "2") {
                                                                    if (currentDoc
                                                                                .fromManager ==
                                                                            "1" ||
                                                                        currentDoc
                                                                                .fromManager ==
                                                                            "1.0") {
                                                                      return Colors
                                                                          .red;
                                                                    }
                                                                  }
                                                                }
                                                                return style.primaryText;
                                                              }(),
                                                            ),
                                                          ),
                                                        ),
                                                        if (item.branchName != null &&
                                                            item.branchName!
                                                                .isNotEmpty)
                                                          Directionality(
                                                            textDirection:
                                                                TextDirection.rtl,
                                                            child: Text(
                                                              item.branchName!,
                                                              textAlign:
                                                                  TextAlign.right,
                                                              style: TextStyle(
                                                                fontSize: 12,
                                                                color:
                                                                    style.secondaryText,
                                                                fontWeight:
                                                                    FontWeight.w400,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (item.isSelected)
                                          SizedBox(
                                            width: Get.width * 0.20,
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () async {
                                                      if (isItemDimmed) return;
                                                      bool isFromManager =
                                                          (item.isFromManager ==
                                                                  "1" ||
                                                              item.isFromManager ==
                                                                  "1.0");
                                                      bool isDeputy = controller
                                                              .managerLevel
                                                              .value ==
                                                          "2";

                                                      if (isDeputy &&
                                                          isFromManager) {
                                                        return;
                                                      }

                                                      if (item.isSelected &&
                                                          item.distributionType !=
                                                              1) {
                                                        controller
                                                            .updateDistributionType(
                                                                item, 1);
                                                        _markDistributionDirty();
                                                        await Future.delayed(
                                                            const Duration(
                                                                milliseconds:
                                                                    10));
                                                        _updateDataFromController();
                                                      }
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 5,
                                                          horizontal: 3),
                                                      decoration: BoxDecoration(
                                                        color: () {
                                                          if (isItemDimmed) {
                                                            return item.distributionType ==
                                                                    1
                                                                ? Colors.grey
                                                                    .shade400
                                                                : style.surface;
                                                          }
                                                          bool isFromManager =
                                                              (item.isFromManager ==
                                                                      "1" ||
                                                                  item.isFromManager ==
                                                                      "1.0");
                                                          bool isDeputy =
                                                              controller
                                                                      .managerLevel
                                                                      .value ==
                                                                  "2";

                                                          if (isDeputy &&
                                                              isFromManager &&
                                                              item.distributionType ==
                                                                  1) {
                                                            return Colors.red;
                                                          }

                                                          return item.distributionType ==
                                                                  1
                                                              ? const Color(
                                                                  0xFF195A8C)
                                                              : style.surface;
                                                        }(),
                                                        borderRadius:
                                                            const BorderRadius
                                                                .horizontal(
                                                                right: Radius
                                                                    .circular(
                                                                        20)),
                                                        border: Border.all(
                                                          color:
                                                              style.borderColor,
                                                          width: 1,
                                                        ),
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      child: Text(
                                                        "أساسي",
                                                        style: TextStyle(
                                                          color: isItemDimmed
                                                              ? (item.distributionType ==
                                                                      1
                                                                  ? Colors.white
                                                                  : Colors.grey
                                                                      .shade400)
                                                              : (item.distributionType ==
                                                                      1
                                                                  ? Colors.white
                                                                  : style
                                                                      .secondaryText),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              item.distributionType ==
                                                                      1
                                                                  ? FontWeight
                                                                      .bold
                                                                  : FontWeight
                                                                      .normal,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () async {
                                                      if (isItemDimmed) return;
                                                      bool isFromManager =
                                                          (item.isFromManager ==
                                                                  "1" ||
                                                              item.isFromManager ==
                                                                  "1.0");
                                                      bool isDeputy = controller
                                                              .managerLevel
                                                              .value ==
                                                          "2";

                                                      if (isDeputy &&
                                                          isFromManager) {
                                                        return;
                                                      }

                                                      if (item.isSelected &&
                                                          item.distributionType !=
                                                              0) {
                                                        controller
                                                            .updateDistributionType(
                                                                item, 0);
                                                        _markDistributionDirty();
                                                        await Future.delayed(
                                                            const Duration(
                                                                milliseconds:
                                                                    10));
                                                        _updateDataFromController();
                                                      }
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 5,
                                                          horizontal: 3),
                                                      decoration: BoxDecoration(
                                                        color: () {
                                                          if (isItemDimmed) {
                                                            return item.distributionType ==
                                                                    0
                                                                ? Colors.grey
                                                                    .shade400
                                                                : style.surface;
                                                          }
                                                          bool isFromManager =
                                                              (item.isFromManager ==
                                                                      "1" ||
                                                                  item.isFromManager ==
                                                                      "1.0");
                                                          bool isDeputy =
                                                              controller
                                                                      .managerLevel
                                                                      .value ==
                                                                  "2";

                                                          if (isDeputy &&
                                                              isFromManager &&
                                                              item.distributionType ==
                                                                  0) {
                                                            return Colors.red;
                                                          }

                                                          return item.distributionType ==
                                                                  0
                                                              ? const Color(
                                                                  0xFF195A8C)
                                                              : style.surface;
                                                        }(),
                                                        borderRadius:
                                                            const BorderRadius
                                                                .horizontal(
                                                                left: Radius
                                                                    .circular(
                                                                        20)),
                                                        border: Border.all(
                                                          color:
                                                              style.borderColor,
                                                          width: 1,
                                                        ),
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      child: Text(
                                                        "معلومية",
                                                        style: TextStyle(
                                                          color: isItemDimmed
                                                              ? (item.distributionType ==
                                                                      0
                                                                  ? Colors.white
                                                                  : Colors.grey
                                                                      .shade400)
                                                              : (item.distributionType ==
                                                                      0
                                                                  ? Colors.white
                                                                  : style
                                                                      .secondaryText),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              item.distributionType ==
                                                                      0
                                                                  ? FontWeight
                                                                      .bold
                                                                  : FontWeight
                                                                      .normal,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    );
                                  }
                                },
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Toggle manager branch (17744)
}
