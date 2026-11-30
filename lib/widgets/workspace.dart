import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import 'workspace_motion.dart';

/// Shared hierarchy for the clinical and owner workspaces.
class WorkspaceHeading extends StatelessWidget {
  const WorkspaceHeading({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.titleKey,
    this.action,
    this.eyebrow = 'LIDIA · ESPACIO DE TRABAJO',
  });
  final String title, subtitle, eyebrow;
  final Key? titleKey;
  final Widget? action;
  final IconData icon;

  @override
  Widget build(BuildContext context) => WorkspaceReveal(
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WorkspaceIcon(icon: icon),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  eyebrow,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppTheme.teal,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 16),
          Text(
            title,
            key: titleKey,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
          ),
        ],
      ),
    ),
  );
}

class WorkspaceIcon extends StatelessWidget {
  const WorkspaceIcon({super.key, required this.icon, this.initial});
  final IconData icon;
  final String? initial;
  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: AppTheme.teal.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(14),
    ),
    alignment: Alignment.center,
    child: initial == null
        ? Icon(icon, color: AppTheme.teal, size: 23)
        : Text(
            initial!,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppTheme.teal,
              fontWeight: FontWeight.w700,
            ),
          ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => WorkspaceReveal(
    child: Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
            ),
          ],
        ],
      ),
    ),
  );
}

class WorkspaceNotice extends StatelessWidget {
  const WorkspaceNotice({
    super.key,
    required this.message,
    this.icon = Icons.info_outline,
  });
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => WorkspaceReveal(
    replay: message,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.teal.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.teal.withValues(alpha: .12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppTheme.teal, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    ),
  );
}

/// Moves metadata below the main text at narrow widths or large text sizes.
/// This keeps long patient names and clinical status labels from competing.
class WorkspaceRecord extends StatelessWidget {
  const WorkspaceRecord({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.initial,
    this.badge,
    this.onTap,
  });
  final Widget title;
  final String subtitle;
  final IconData icon;
  final String? initial;
  final Widget? badge;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => WorkspaceReveal(
    child: Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WorkspaceIcon(icon: icon, initial: initial),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle.merge(
                      style: Theme.of(context).textTheme.titleMedium,
                      child: title,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                    ),
                    if (badge != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: badge!,
                      ),
                  ],
                ),
              ),
              if (onTap != null)
                const Padding(
                  padding: EdgeInsets.only(left: 4, top: 10),
                  child: Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: AppTheme.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A bounded canvas for phone, landscape and tablet without nesting scroll views.
class WorkspaceBody extends StatelessWidget {
  const WorkspaceBody({super.key, required this.child, this.motionKey});
  final Object? motionKey;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final content = ColoredBox(
      color: AppTheme.canvas,
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: child,
          ),
        ),
      ),
    );
    return motionKey == null
        ? content
        : WorkspaceReveal(replay: motionKey, child: content);
  }
}
