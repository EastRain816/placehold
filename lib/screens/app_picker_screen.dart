import 'package:flutter/material.dart';

import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

/// 차단할 앱 선택 (디자인의 App Row 컴포넌트 재사용). 선택 결과를 돌려준다.
class AppPickerScreen extends StatefulWidget {
  final List<BlockedApp> initial;
  const AppPickerScreen({super.key, required this.initial});

  static Future<List<BlockedApp>?> open(BuildContext context, List<BlockedApp> initial) =>
      Navigator.of(context).push<List<BlockedApp>>(MaterialPageRoute(builder: (_) => AppPickerScreen(initial: initial)));

  @override
  State<AppPickerScreen> createState() => _AppPickerScreenState();
}

class _AppPickerScreenState extends State<AppPickerScreen> {
  late final Map<String, BlockedApp> selected = {for (final a in widget.initial) a.pkg: a};
  List<InstalledApp>? apps;
  String query = '';
  final searchCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Native.installedApps().then((l) => setState(() => apps = l));
  }

  @override
  Widget build(BuildContext context) {
    final list = (apps ?? []).where((a) => query.isEmpty || a.label.toLowerCase().contains(query.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            NavBar(
              title: '차단할 앱 (${selected.length})',
              leadingIcon: 'close',
              onLeading: () => Navigator.pop(context),
              actionLabel: '완료',
              onAction: () => Navigator.pop(context, selected.values.toList()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: InputField(
                controller: searchCtl,
                hint: '앱 이름 검색',
                prefix: icon('search', size: 20),
                onSubmitted: (v) => setState(() => query = v.trim()),
              ),
            ),
            Expanded(
              child: apps == null
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : ListView(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
                      children: [
                        CardGroup(
                          dividerInset: 74,
                          children: [
                            for (final a in list)
                              AppRow(
                                pkg: a.pkg,
                                label: a.label,
                                iconBytes: a.icon,
                                onTap: () => setState(() => selected.containsKey(a.pkg)
                                    ? selected.remove(a.pkg)
                                    : selected[a.pkg] = BlockedApp(a.pkg, a.label)),
                                trailing: SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: Center(
                                    child: Icon(
                                      selected.containsKey(a.pkg) ? Icons.check_circle_rounded : Icons.circle_outlined,
                                      color: selected.containsKey(a.pkg) ? AppColors.primary : AppColors.fillMuted,
                                      size: 24,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
