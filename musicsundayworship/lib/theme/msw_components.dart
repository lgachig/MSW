import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Botón principal de acción (#4F7DF3) con altura mínima accesible.
class MswPrimaryButton extends StatelessWidget {
  const MswPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final child = icon == null
        ? FilledButton(onPressed: onPressed, child: Text(label))
        : FilledButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 20),
            label: Text(label),
          );
    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}

/// Botón secundario con superficie neutra y borde del sistema (incluye Cancelar).
class MswSecondaryButton extends StatelessWidget {
  const MswSecondaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final child = icon == null
        ? OutlinedButton(onPressed: onPressed, child: Text(label))
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 20),
            label: Text(label),
          );
    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}

/// Botón destructivo: superficie limpia con borde y texto rojo.
class MswDestructiveButton extends StatelessWidget {
  const MswDestructiveButton({
    super.key,
    required this.label,
    this.onPressed,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: tokens.surface,
        foregroundColor: tokens.destructive,
        side: BorderSide(color: tokens.destructive),
        minimumSize: const Size(MswSpacing.minTouchTarget, 52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MswRadius.lg),
        ),
      ),
      child: Text(label),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Tarjeta base plana con borde sutil de 1 px sobre el token `surface`.
class MswSurfaceCard extends StatelessWidget {
  const MswSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MswSpacing.md),
    this.onTap,
    this.borderColor,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(MswRadius.lg),
      side: BorderSide(color: borderColor ?? tokens.border),
    );
    return Material(
      color: backgroundColor ?? tokens.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: MswSpacing.minTouchTarget,
                ),
                child: Padding(padding: padding, child: child),
              ),
            ),
    );
  }
}

/// Tarjeta de opción interactiva (para menús, hojas inferiores y listas de acción).
class MswActionTileCard extends StatelessWidget {
  const MswActionTileCard({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final titleColor = destructive
        ? tokens.destructive
        : theme.colorScheme.onSurface;

    return MswSurfaceCard(
      onTap: onTap,
      borderColor: destructive ? tokens.destructive : tokens.border,
      padding: const EdgeInsets.symmetric(
        horizontal: MswSpacing.md,
        vertical: MswSpacing.sm,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: MswSpacing.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: titleColor,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: MswSpacing.xs),
          trailing ??
              Icon(
                Icons.chevron_right,
                color: destructive ? tokens.destructive : tokens.subtleText,
              ),
        ],
      ),
    );
  }
}

/// Badge compacto para metadatos musicales (tono, BPM, compás).
class MswMetaBadge extends StatelessWidget {
  const MswMetaBadge({
    super.key,
    required this.label,
    this.isChordOrPulse = false,
    this.monospace = true,
  });

  final String label;
  final bool isChordOrPulse;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final textColor = isChordOrPulse
        ? tokens.chord
        : theme.colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(MswRadius.sm),
        border: Border.all(color: tokens.border),
      ),
      child: Text(
        label,
        style: monospace
            ? AppTheme.monoStyle(
                context,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: textColor,
              )
            : theme.textTheme.labelMedium?.copyWith(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
      ),
    );
  }
}

/// Campo de texto con estilo consistente sobre la retícula de 8 px.
class MswTextField extends StatelessWidget {
  const MswTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.onChanged,
    this.keyboardType,
    this.maxLines = 1,
    this.minLines,
    this.style,
    this.enabled = true,
    this.textInputAction,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final int? maxLines;
  final int? minLines;
  final TextStyle? style;
  final bool enabled;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    keyboardType: keyboardType,
    maxLines: maxLines,
    minLines: minLines,
    style: style,
    enabled: enabled,
    textInputAction: textInputAction,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
    ),
  );
}

/// Estructura estándar de hoja inferior modal (handle, botón cerrar, título y contenido).
class MswBottomSheetScaffold extends StatelessWidget {
  const MswBottomSheetScaffold({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.closeButtonKey,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Key? closeButtonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          MswSpacing.md,
          MswSpacing.sm,
          MswSpacing.md,
          MswSpacing.lg + bottomInset,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.subtleText.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: closeButtonKey,
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: MswSpacing.xs),
              Text(title, style: theme.textTheme.headlineSmall),
              if (subtitle != null) ...[
                const SizedBox(height: MswSpacing.xxs),
                Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
              const SizedBox(height: MswSpacing.md),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre una hoja inferior modal con el estilo del sistema de diseño.
Future<T?> showMswBottomSheet<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
  String? subtitle,
  Key? closeButtonKey,
  bool isScrollControlled = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  useSafeArea: true,
  builder: (sheetContext) => MswBottomSheetScaffold(
    title: title,
    subtitle: subtitle,
    closeButtonKey: closeButtonKey,
    child: builder(sheetContext),
  ),
);

/// Hoja de confirmación destructiva con botón secundario de cancelar y botón rojo destructivo.
Future<bool> showMswConfirmSheet({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  Key? cancelButtonKey,
  Key? confirmButtonKey,
}) async {
  final result = await showMswBottomSheet<bool>(
    context: context,
    title: title,
    subtitle: message,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MswSecondaryButton(
          key: cancelButtonKey,
          label: cancelLabel,
          onPressed: () => Navigator.of(sheetContext).pop(false),
        ),
        const SizedBox(height: MswSpacing.sm),
        MswDestructiveButton(
          key: confirmButtonKey,
          label: confirmLabel,
          onPressed: () => Navigator.of(sheetContext).pop(true),
        ),
      ],
    ),
  );
  return result ?? false;
}
