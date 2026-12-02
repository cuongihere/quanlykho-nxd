import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color = Colors.white,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: AppColors.line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.onBack,
  });
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final heading = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onBack != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Quay lại',
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
      if (constraints.maxWidth < 650) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading,
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(spacing: 8, runSpacing: 8, children: actions),
              ),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: heading),
          const SizedBox(width: 20),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      );
    },
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (subtitle != null)
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      ?action,
    ],
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(
    this.text, {
    super.key,
    this.color = AppColors.green,
    this.background = AppColors.greenLight,
    this.icon,
    this.compact = false,
  });
  final String text;
  final Color color;
  final Color background;
  final IconData? icon;
  final bool compact;
  factory StatusPill.unit(String status) {
    final pair = switch (status) {
      'available' => (AppColors.green, AppColors.greenLight),
      'reserved' => (AppColors.amber, AppColors.amberLight),
      'assembled' => (AppColors.purple, AppColors.purpleLight),
      'damaged' => (AppColors.red, AppColors.blush),
      _ => (AppColors.muted, const Color(0xFFEDF0EE)),
    };
    return StatusPill(
      uiUnitStatusLabel(status),
      color: pair.$1,
      background: pair.$2,
    );
  }
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 8 : 10,
      vertical: compact ? 4 : 6,
    ),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
        ] else ...[
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.detail,
    this.color = AppColors.green,
    this.background = AppColors.greenLight,
    this.onTap,
  });
  final String label;
  final String value;
  final IconData icon;
  final String? detail;
  final Color color;
  final Color background;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: AppColors.line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const Spacer(),
                if (onTap != null)
                  const Icon(
                    Icons.north_east_rounded,
                    size: 15,
                    color: AppColors.muted,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              value,
              style: TextStyle(
                fontSize: 27,
                height: 1.1,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
              maxLines: 2,
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  detail!,
                  style: const TextStyle(fontSize: 10, color: AppColors.muted),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inventory_2_outlined,
    this.action,
  });
  final String title;
  final String message;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 24),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: AppColors.greenLight,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: AppColors.green),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    ),
  );
}

class InfoNotice extends StatelessWidget {
  const InfoNotice({
    super.key,
    required this.message,
    this.title,
    this.error = false,
    this.warning = false,
    this.action,
  });
  final String message;
  final String? title;
  final bool error;
  final bool warning;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final color = error
        ? AppColors.red
        : warning
        ? AppColors.amber
        : AppColors.green;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: error
            ? AppColors.blush
            : warning
            ? AppColors.amberLight
            : AppColors.greenLight,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            error || warning
                ? Icons.info_outline_rounded
                : Icons.check_circle_outline_rounded,
            color: color,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  message,
                  style: TextStyle(fontSize: 12, color: color, height: 1.45),
                ),
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: action!,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProductArt extends StatelessWidget {
  const ProductArt({
    super.key,
    required this.name,
    required this.category,
    this.size = 46,
    this.imageBytes,
  });
  final String name;
  final String category;
  final double size;
  final Uint8List? imageBytes;
  @override
  Widget build(BuildContext context) {
    final lower = '$name $category'.toLowerCase();
    final isVase =
        lower.contains('bình') &&
        !lower.contains('thành phẩm') &&
        !lower.contains('bình hoa');
    final isLeaf = lower.contains('lá') || lower.contains('phụ kiện');
    final petals = lower.contains('đỏ')
        ? const Color(0xFFC25E70)
        : lower.contains('hồng') && !lower.contains('trắng')
        ? const Color(0xFFE2AFBF)
        : const Color(0xFFF7F5E9);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isVase ? const Color(0xFFF0EFEA) : const Color(0xFFEEF3EB),
        borderRadius: BorderRadius.circular(size > 80 ? 14 : 9),
      ),
      child: imageBytes != null
          ? Image.memory(
              imageBytes!,
              fit: BoxFit.cover,
              errorBuilder: (_, error, stack) => Icon(
                Icons.broken_image_outlined,
                color: AppColors.muted,
                size: size * .4,
              ),
            )
          : CustomPaint(
              painter: _ProductPainter(
                isVase: isVase,
                isLeaf: isLeaf,
                petals: petals,
              ),
            ),
    );
  }
}

class _ProductPainter extends CustomPainter {
  const _ProductPainter({
    required this.isVase,
    required this.isLeaf,
    required this.petals,
  });
  final bool isVase;
  final bool isLeaf;
  final Color petals;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..isAntiAlias = true;
    if (isVase) {
      final path = Path()
        ..moveTo(w * .38, h * .2)
        ..lineTo(w * .62, h * .2)
        ..cubicTo(w * .55, h * .42, w * .82, h * .56, w * .7, h * .82)
        ..quadraticBezierTo(w * .5, h * .9, w * .3, h * .82)
        ..cubicTo(w * .18, h * .56, w * .45, h * .42, w * .38, h * .2)
        ..close();
      paint.shader = const LinearGradient(
        colors: [Color(0xFFD9DDD3), Color(0xFFFAFBF4), Color(0xFFC9CFC5)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
      canvas.drawPath(path, paint);
      paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFBDC6B7);
      canvas.drawPath(path, paint);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * .5, h * .2),
          width: w * .24,
          height: h * .045,
        ),
        paint,
      );
      return;
    }
    paint
      ..color = const Color(0xFF6B9662)
      ..strokeWidth = w * .024
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(w * .51, h * .9)
        ..quadraticBezierTo(w * .45, h * .64, w * .53, h * .35),
      paint,
    );
    paint.style = PaintingStyle.fill;
    canvas.save();
    canvas.translate(w * .45, h * .66);
    canvas.rotate(-.6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * .28, height: h * .12),
      paint,
    );
    canvas.restore();
    canvas.save();
    canvas.translate(w * .6, h * .73);
    canvas.rotate(.55);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * .25, height: h * .1),
      paint,
    );
    canvas.restore();
    if (isLeaf) {
      for (var i = 0; i < 4; i++) {
        canvas.save();
        canvas.translate(w * (i.isEven ? .39 : .6), h * (.23 + i * .11));
        canvas.rotate(i.isEven ? -.7 : .7);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: w * .3, height: h * .15),
          paint,
        );
        canvas.restore();
      }
      return;
    }
    final center = Offset(w * .51, h * .37);
    for (var i = 0; i < 7; i++) {
      final angle = math.pi * 2 * i / 7;
      final p =
          center +
          Offset(math.cos(angle) * w * .125, math.sin(angle) * h * .125);
      paint
        ..style = PaintingStyle.fill
        ..color = petals;
      canvas.drawCircle(p, w * .135, paint);
      paint
        ..style = PaintingStyle.stroke
        ..color = Color.lerp(petals, const Color(0xFFB49F9E), .3)!
        ..strokeWidth = .7;
      canvas.drawCircle(p, w * .135, paint);
    }
    paint
      ..style = PaintingStyle.fill
      ..color = Color.lerp(petals, const Color(0xFFB88E70), .22)!;
    canvas.drawCircle(center, w * .09, paint);
    paint
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFC4B185)
      ..strokeWidth = .8;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: w * .055),
      0,
      math.pi * 1.5,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_ProductPainter old) =>
      old.isVase != isVase || old.isLeaf != isLeaf || old.petals != petals;
}

class FormColumns extends StatelessWidget {
  const FormColumns({super.key, required this.children, this.minWidth = 230});
  final List<Widget> children;
  final double minWidth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final two = constraints.maxWidth >= minWidth * 2 + 16;
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: children
            .map(
              (child) => SizedBox(
                width: two
                    ? (constraints.maxWidth - 16) / 2
                    : constraints.maxWidth,
                child: child,
              ),
            )
            .toList(),
      );
    },
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Xác nhận',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Text(message),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;

void showFeedback(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.red : AppColors.ink,
      ),
    );
}

class AsyncActionButton extends StatefulWidget {
  const AsyncActionButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon = Icons.check_rounded,
    this.outlined = false,
  });
  final Future<void> Function()? onPressed;
  final String label;
  final IconData icon;
  final bool outlined;
  @override
  State<AsyncActionButton> createState() => _AsyncActionButtonState();
}

class _AsyncActionButtonState extends State<AsyncActionButton> {
  bool _busy = false;
  Future<void> _run() async {
    if (_busy || widget.onPressed == null) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (error) {
      if (mounted) {
        showFeedback(
          context,
          error.toString().replaceFirst('Exception: ', ''),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = _busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(widget.icon, size: 18);
    final callback = widget.onPressed == null || _busy ? null : _run;
    return widget.outlined
        ? OutlinedButton.icon(
            onPressed: callback,
            icon: icon,
            label: Text(widget.label),
          )
        : FilledButton.icon(
            onPressed: callback,
            icon: icon,
            label: Text(_busy ? 'Đang xử lý…' : widget.label),
          );
  }
}
