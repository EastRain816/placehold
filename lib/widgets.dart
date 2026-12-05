import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'native.dart';
import 'theme.dart';

Widget icon(String name, {double? size, double? width, double? height}) =>
    SvgPicture.asset('assets/icons/$name.svg', width: width ?? size, height: height ?? size);

// ---------------------------------------------------------------- Tab Bar (17:63)
class AppTabBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const AppTabBar({super.key, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const items = [('홈', 'tab_home'), ('기록', 'tab_record'), ('장소', 'tab_place'), ('설정', 'tab_settings')];
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: EdgeInsets.only(top: 10, bottom: bottom > 0 ? bottom : 16),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    icon(i == index ? '${items[i].$2}_active' : items[i].$2, size: 24),
                    const SizedBox(height: 4),
                    Text(
                      items[i].$1,
                      style: AppText.w(11, i == index ? AppText.bold : AppText.medium,
                          color: i == index ? AppColors.primary : AppColors.textTertiary),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Button/Primary (17:69)
class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const PrimaryButton({super.key, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: Material(
        color: onTap == null ? AppColors.primary.withValues(alpha: 0.4) : AppColors.primary,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Center(child: Text(label, style: AppText.w(17, AppText.bold, color: AppColors.surface))),
        ),
      ),
    );
  }
}

class TextLinkButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color color;
  const TextLinkButton({super.key, required this.label, required this.onTap, this.color = AppColors.textSecondary});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 48,
        width: double.infinity,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Center(child: Text(label, style: AppText.w(15, AppText.medium, color: color))),
        ),
      );
}

// ---------------------------------------------------------------- Toggle (17:68)
class AppToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const AppToggle({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 51,
        height: 31,
        child: CupertinoSwitch(value: value, onChanged: onChanged, activeTrackColor: AppColors.primary),
      );
}

// ---------------------------------------------------------------- List Row (17:71)
class ListRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? value;
  final bool valueEmphasis; // "현재 위치"처럼 파란 굵은 값
  final bool chevron;
  final bool? toggle;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onTap;
  final Color? titleColor;

  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.valueEmphasis = false,
    this.chevron = true,
    this.toggle,
    this.onToggle,
    this.onTap,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap ?? (toggle != null ? () => onToggle?.call(!toggle!) : null),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.w(16, AppText.medium, color: titleColor)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: AppText.w(13, AppText.regular, color: AppColors.textSecondary)),
                  ],
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 12),
              Text(
                value!,
                style: valueEmphasis
                    ? AppText.w(13, AppText.bold, color: AppColors.primary)
                    : AppText.w(14, AppText.regular, color: AppColors.textSecondary),
              ),
            ],
            if (toggle != null) ...[
              const SizedBox(width: 12),
              AppToggle(value: toggle!, onChanged: (v) => onToggle?.call(v)),
            ],
            if (chevron) ...[
              const SizedBox(width: 12),
              icon('chevron_right', size: 20),
            ],
          ],
        ),
      ),
    );
  }
}

/// 흰 카드 + 왼쪽 들여쓴 구분선 (Card / Divider)
class CardGroup extends StatelessWidget {
  final List<Widget> children;
  final double dividerInset;
  const CardGroup({super.key, required this.children, this.dividerInset = 20});

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(Padding(
          padding: EdgeInsets.only(left: dividerInset),
          child: const Divider(height: 1, thickness: 1, color: AppColors.border),
        ));
      }
      items.add(children[i]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Material(color: AppColors.surface, child: Column(children: items)),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const SectionLabel(this.text, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            Expanded(child: Text(text, style: AppText.w(14, AppText.medium, color: AppColors.textSecondary))),
            if (action != null)
              GestureDetector(
                onTap: onAction,
                child: Text(action!, style: AppText.w(14, AppText.bold, color: AppColors.primary)),
              ),
          ],
        ),
      );
}

class Caption extends StatelessWidget {
  final String text;
  const Caption(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Text(text, style: AppText.w(13, AppText.regular, color: AppColors.textTertiary)),
      );
}

class LargeTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const LargeTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(child: Text(text, style: AppText.w(28, AppText.bold, spacing: -0.56))),
            ?trailing,
          ],
        ),
      );
}

// ---------------------------------------------------------------- Segmented (18:200)
class Segmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final double itemHeight;
  final double fontSize;
  final Color background;
  const Segmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.itemHeight = 40,
    this.fontSize = 15,
    this.background = AppColors.fillMuted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(options[i].$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: itemHeight,
                  alignment: Alignment.center,
                  decoration: options[i].$1 == selected
                      ? BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1))],
                        )
                      : null,
                  child: Text(
                    options[i].$2,
                    style: options[i].$1 == selected
                        ? AppText.w(fontSize, AppText.bold, color: AppColors.primary)
                        : AppText.w(fontSize, AppText.medium, color: AppColors.textSecondary),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- App Icon (19:166)
/// 디자인에 그려진 4개 앱은 Figma 글리프를 쓰고, 나머지 앱은 기기에 설치된 실제 아이콘을 쓴다.
const _knownApps = <String, (String, Color)>{
  'com.google.android.youtube': ('app_youtube', Color(0xFFFDECEC)),
  'com.instagram.android': ('app_instagram', Color(0xFFF4ECFB)),
  'com.kakao.talk': ('app_kakaotalk', Color(0xFFFFF4CC)),
  'com.netflix.mediaclient': ('app_netflix', Color(0xFF16181D)),
};

class AppIconBox extends StatelessWidget {
  final String pkg;
  final double size; // 40 (목록) / 72 (차단 화면)
  final Uint8List? fallbackIcon;
  const AppIconBox({super.key, required this.pkg, this.size = 40, this.fallbackIcon});

  @override
  Widget build(BuildContext context) {
    final radius = size * 0.3;
    final known = _knownApps[pkg];
    if (known != null) {
      final glyph = size >= 72 && pkg == 'com.google.android.youtube' ? 'app_youtube_large' : known.$1;
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: known.$2, borderRadius: BorderRadius.circular(radius)),
        child: icon(glyph, size: size * 0.55),
      );
    }
    Widget img(Uint8List bytes) => ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.memory(bytes, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true),
        );
    if (fallbackIcon != null) return img(fallbackIcon!);
    return FutureBuilder<Uint8List?>(
      future: Native.appIcon(pkg),
      builder: (context, snap) => snap.data != null
          ? img(snap.data!)
          : Container(
              width: size,
              height: size,
              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(radius)),
            ),
    );
  }
}

// ---------------------------------------------------------------- App Row (19:167)
class AppRow extends StatelessWidget {
  final String pkg;
  final String label;
  final VoidCallback? onDelete;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Uint8List? iconBytes;
  const AppRow({super.key, required this.pkg, required this.label, this.onDelete, this.trailing, this.onTap, this.iconBytes});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
        child: Row(
          children: [
            AppIconBox(pkg: pkg, fallbackIcon: iconBytes),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: AppText.w(16, AppText.medium), overflow: TextOverflow.ellipsis)),
            if (onDelete != null)
              SizedBox(
                width: 40,
                height: 40,
                child: IconButton(onPressed: onDelete, icon: icon('trash', size: 20), padding: EdgeInsets.zero),
              ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 반경 미리보기 (Map 18:195 / 20:208)
/// 실제 지도 타일 대신 디자인과 같은 추상 지도를 그린다. 원 크기는 선택한 반경에 비례한다.
class RadiusPreview extends StatelessWidget {
  final int radius;
  final double height;
  final String? address;
  final bool outlined; // 04 장소 설정: 연한 테두리 / 07 새 장소: 진한 테두리
  const RadiusPreview({super.key, required this.radius, this.height = 200, this.address, this.outlined = true});

  /// 디자인 기준: 50m → 96px (07), 100m → 132px (04). 25m는 같은 흐름으로 64px.
  static double circleSize(int r) => switch (r) {
        <= 25 => 64,
        <= 50 => 96,
        _ => 132,
      };

  @override
  Widget build(BuildContext context) {
    final s = circleSize(radius);
    // 원이 아래 주소 칩(높이 26 + 여백 12)과 겹치면 원과 중심점을 그만큼 위로 올린다
    final hasAddress = address != null && address!.isNotEmpty;
    final overlap = hasAddress ? (height / 2 + s / 2) - (height - 12 - 26 - 6) : 0.0;
    final dy = overlap > 0 ? -overlap : 0.0;
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(0, dy),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: SizedBox(
                key: ValueKey(radius),
                width: s,
                height: s,
                child: outlined
                    ? Stack(children: [icon('radius_fill', size: s), icon('radius_outline', size: s)])
                    : icon('radius_small', size: s),
              ),
            ),
          ),
          // Center: 16px 원 + 3px 흰 테두리 (SVG는 테두리 포함 22px)
          Transform.translate(offset: Offset(0, dy), child: icon('map_center', size: 22)),
          if (address != null && address!.isNotEmpty)
            Positioned(
              left: 12,
              bottom: 12,
              right: 12,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                  child: Text(address!,
                      style: AppText.w(12, AppText.medium, color: AppColors.textSecondary), overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Nav Bar (18:179 / 20:193)
class NavBar extends StatelessWidget {
  final String title;
  final String leadingIcon; // chevron_left | close
  final VoidCallback onLeading;
  final String? actionLabel;
  final VoidCallback? onAction;
  const NavBar({super.key, required this.title, required this.leadingIcon, required this.onLeading, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    final leadingSize = leadingIcon == 'close' ? 24.0 : 26.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 20, 6),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onLeading,
              child: Align(alignment: Alignment.centerLeft, child: icon(leadingIcon, size: leadingSize)),
            ),
          ),
          Expanded(child: Text(title, textAlign: TextAlign.center, style: AppText.w(17, AppText.bold))),
          SizedBox(
            width: 44,
            height: 44,
            child: actionLabel == null
                ? null
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onAction,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(actionLabel!, style: AppText.w(16, AppText.bold, color: AppColors.primary)),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class InputField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final Widget? prefix;
  final ValueChanged<String>? onSubmitted;
  const InputField({super.key, required this.controller, this.hint = '', this.prefix, this.onSubmitted});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
        padding: EdgeInsets.symmetric(horizontal: prefix == null ? 18 : 16),
        child: Row(
          children: [
            if (prefix != null) ...[prefix!, const SizedBox(width: 10)],
            Expanded(
              child: TextField(
                controller: controller,
                onSubmitted: onSubmitted,
                textInputAction: onSubmitted != null ? TextInputAction.search : TextInputAction.done,
                style: AppText.w(16, AppText.medium),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: AppText.w(16, AppText.medium, color: AppColors.textTertiary),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: prefix == null ? 16 : 14.5),
                ),
              ),
            ),
          ],
        ),
      );
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
}
