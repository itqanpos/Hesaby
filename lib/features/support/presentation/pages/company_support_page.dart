// lib/features/support/presentation/pages/company_support_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/utils/logger.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../domain/entities/company_ticket.dart';
import '../../domain/repositories/company_ticket_repository.dart';
import '../providers/company_ticket_providers.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../app/theme/app_colors.dart';

// ============================================================================
// UI
// ============================================================================

class CompanySupportPage extends ConsumerWidget {
  const CompanySupportPage({super.key});

  Future<void> _showNewTicketDialog(BuildContext context, WidgetRef ref) async {
    final bool? created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _NewTicketDialog(),
    );
    if (created == true) ref.invalidate(companyTicketsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncTickets = ref.watch(companyTicketsProvider);
    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.add,
          label: 'تذكرة جديدة',
          onSelected: () => _showNewTicketDialog(context, ref),
        ),
      ],
      appBar: AppBar(title: const Text('الدعم الفني')),
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(companyTicketsProvider);
          await ref.read(companyTicketsProvider.future);
        },
        child: asyncTickets.when(
        loading: () => const AppLoader(),
        error: (Object e, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل التذاكر',
          message: 'حدث خطأ: $e',
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(companyTicketsProvider),
        ),
        data: (List<CompanyTicket> tickets) {
          if (tickets.isEmpty) {
            return AppEmptyView(
              icon: Icons.support_agent,
              title: 'لا توجد تذاكر',
              message: 'إذا واجهت أي مشكلة، اضغط على زر "تذكرة جديدة" وسنقوم بمساعدتك.',
              // الزرار بقى فوق القايمة مش في الهيدر، فالحالة الفاضية لازم
              // يبقى فيها نفس الإجراء بدل ما الرسالة تشاور على زرار مش موجود.
              action: AppButton(
                label: 'تذكرة جديدة',
                icon: Icons.add,
                onPressed: () => _showNewTicketDialog(context, ref),
              ),
            );
          }

          if (desk) {
            // الويندوز: عنوان الصفحة و«تذكرة جديدة» في سطر واحد فوق،
            // والتذاكر في عمودين بدل قايمة واحدة.
            final ThemeData theme = Theme.of(context);
            return ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s24),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () {
                        if (context.mounted) {
                          context.pop();
                        }
                      },
                      icon: const Icon(Icons.arrow_forward),
                      tooltip: 'رجوع',
                    ),
                    const SizedBox(width: AppSpacing.s4),
                    Text(
                      'الدعم الفني',
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: AppSpacing.s10),
                    Expanded(
                      child: Text(
                        'تذاكرك مع فريق الدعم وردودهم عليها.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => _showNewTicketDialog(context, ref),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('تذكرة جديدة'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s12),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints c) {
                    final int columns = c.maxWidth >= 900 ? 2 : 1;
                    const double gap = 10;
                    final double width =
                        (c.maxWidth - gap * (columns - 1)) / columns;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: <Widget>[
                        for (final CompanyTicket ticket in tickets)
                          SizedBox(
                            width: width,
                            child: _CompanyTicketCard(ticket: ticket),
                          ),
                      ],
                    );
                  },
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار في الهيدر.
              Row(
                children: <Widget>[
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () => _showNewTicketDialog(context, ref),
                    icon: const Icon(Icons.add, size: AppSpacing.s18),
                    label: const Text('تذكرة جديدة'),
                  ),
                ],
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.s16),
                  itemCount: tickets.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.s8),
                  itemBuilder: (context, index) {
                    return _CompanyTicketCard(ticket: tickets[index]);
                  },
                ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }
}

class _CompanyTicketCard extends StatelessWidget {
  const _CompanyTicketCard({required this.ticket});
  final CompanyTicket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => _CompanyTicketDetailPage(ticket: ticket)),
      ),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        padding: const EdgeInsets.all(AppSpacing.s12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(ticket.subject, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s2),
                  decoration: BoxDecoration(
                    color: ticket.status == 'resolved' ? AppColors.chipOkBg : scheme.errorContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    ticket.statusLabel,
                    style: TextStyle(
                      color: ticket.status == 'resolved' ? AppColors.success : scheme.onErrorContainer,
                      fontSize: AppFontSize.f10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              ticket.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.s8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                DateFormat('yyyy/MM/dd').format(ticket.createdAt.toLocal()),
                style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Ticket Detail Page (للشركة)
// ============================================================================

class _CompanyTicketDetailPage extends ConsumerStatefulWidget {
  final CompanyTicket ticket;
  const _CompanyTicketDetailPage({required this.ticket});

  @override
  ConsumerState<_CompanyTicketDetailPage> createState() => _CompanyTicketDetailPageState();
}

class _CompanyTicketDetailPageState extends ConsumerState<_CompanyTicketDetailPage> {
  final TextEditingController _replyController = TextEditingController();
  bool _isSending = false;
  List<CompanyTicketReply> _replies = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadReplies();
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _loadReplies() async {
    try {
      final List<CompanyTicketReply> replies = await ref
          .read(companyTicketRepositoryProvider)
          .listReplies(widget.ticket.id);
      if (mounted) {
        setState(() {
          _replies = replies;
          _isLoading = false;
        });
      }
    } on CompanyTicketException catch (error, stackTrace) {
      AppLogger.error('Failed to load ticket replies', error, stackTrace);
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendReply() async {
    final msg = _replyController.text.trim();
    if (msg.isEmpty) return;

    setState(() => _isSending = true);
    try {
      await ref.read(companyTicketRepositoryProvider).replyToTicket(
            ticketId: widget.ticket.id,
            message: msg,
          );
      _replyController.clear();
      await _loadReplies();
    } on CompanyTicketException catch (error, stackTrace) {
      AppLogger.error('Failed to send a ticket reply', error, stackTrace);
      if (mounted) {
        showAppError(context, 'خطأ: $error');
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppShell(
      appBar: AppBar(title: Text(widget.ticket.subject)),
      body: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.s16),
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.s12),
                  decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                  child: Text(widget.ticket.description, style: theme.textTheme.bodyMedium),
                ),
                const SizedBox(height: AppSpacing.s24),
                if (_isLoading)
                  const Center(child: CircularProgressIndicator())
                else
                  ..._replies.map((r) => _CompanyReplyBubble(reply: r)),
              ],
            ),
          ),
          if (widget.ticket.status != 'resolved')
            Container(
              padding: const EdgeInsets.all(AppSpacing.s12),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: AppTextField(
                      controller: _replyController,
                      hint: 'اكتب ردك هنا...',
                      enabled: !_isSending,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  IconButton.filled(
                    onPressed: _isSending ? null : _sendReply,
                    icon: _isSending
                        ? const SizedBox(width: AppSpacing.s20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                  )
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CompanyReplyBubble extends StatelessWidget {
  const _CompanyReplyBubble({required this.reply});
  final CompanyTicketReply reply;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bool isAdmin = reply.isAdminReply;

    return Align(
      alignment: isAdmin ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.s8),
        padding: const EdgeInsets.all(AppSpacing.s12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: isAdmin ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(12),
            topRight: const Radius.circular(12),
            bottomLeft: isAdmin ? const Radius.circular(12) : Radius.zero,
            bottomRight: isAdmin ? Radius.zero : const Radius.circular(12),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (isAdmin) ...[
              Text('الدعم الفني', style: TextStyle(fontSize: AppFontSize.f10, fontWeight: FontWeight.bold, color: scheme.onPrimaryContainer)),
              const SizedBox(height: AppSpacing.s4),
            ],
            Text(reply.message, style: TextStyle(color: isAdmin ? scheme.onPrimaryContainer : scheme.onSurface)),
            const SizedBox(height: AppSpacing.s4),
            Text(
              DateFormat('HH:mm').format(reply.createdAt.toLocal()),
              style: TextStyle(fontSize: AppFontSize.f10, color: (isAdmin ? scheme.onPrimaryContainer : scheme.onSurface).withValues(alpha: 0.6)),
            )
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// New Ticket Dialog
// ============================================================================

class _NewTicketDialog extends ConsumerStatefulWidget {
  const _NewTicketDialog();
  @override
  ConsumerState<_NewTicketDialog> createState() => _NewTicketDialogState();
}

class _NewTicketDialogState extends ConsumerState<_NewTicketDialog> {
  final _subjectCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _subjectCtrl.dispose(); _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final subject = _subjectCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final companyId = ref.read(companyContextProvider).currentCompany?.id;

    if (subject.isEmpty || desc.isEmpty || companyId == null) {
      setState(() => _error = 'الرجاء ملء جميع الحقول');
      return;
    }

    setState(() { _isLoading = true; _error = null; });

    try {
      await ref.read(companyTicketRepositoryProvider).createTicket(
            companyId: companyId,
            subject: subject,
            description: desc,
            priority: 'medium',
          );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on CompanyTicketException catch (error, stackTrace) {
      AppLogger.error('Failed to create a support ticket', error, stackTrace);
      if (!mounted) return;
      setState(() { _isLoading = false; _error = 'خطأ: $error'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تذكرة دعم جديدة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(controller: _subjectCtrl, label: 'موضوع المشكلة'),
            const SizedBox(height: AppSpacing.s12),
            AppTextField(controller: _descCtrl, label: 'وصف المشكلة', maxLines: 4),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.s12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _isLoading ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
        AppButton(label: 'إرسال', isLoading: _isLoading, onPressed: _isLoading ? null : _submit),
      ],
    );
  }
}
