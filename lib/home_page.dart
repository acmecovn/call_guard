// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'call_guard_api.dart';
import 'rule_engine.dart';

const Color _danger = Color(0xFFE5484D);
const Color _safe = Color(0xFF2FBF71);
const Color _warning = Color(0xFFF5A524);

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final CallGuardApi _api = CallGuardApi();
  final TextEditingController _testController = TextEditingController();

  GuardStatus? _status;
  String? _error;
  bool _busy = false;
  String _testNumber = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _testController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load(silent: true);
    }
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final status = await _api.load();
      if (!mounted) return;
      setState(() {
        _status = status;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      if (_status == null) {
        setState(() => _error = 'Không đọc được trạng thái từ Android.');
      } else if (!silent) {
        _snack('Không tải lại được trạng thái.');
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on PlatformException catch (error) {
      _snack(error.message ?? 'Không thao tác được, thử lại nhé.');
    } catch (_) {
      _snack('Có lỗi xảy ra, thử lại nhé.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _requestRole() async {
    await _run(() async {
      await _api.requestScreeningRole();
      await _load(silent: true);
      if (mounted && _status?.roleHeld != true) {
        _snack('Chưa được cấp quyền. Hãy bấm “Cấp quyền” và chọn Cho phép.');
      }
    });
  }

  Future<void> _requestCallLog() async {
    await _run(() async {
      await _api.requestCallLogPermission();
      await _load(silent: true);
      if (mounted && _status?.callLogGranted != true) {
        _snack('Chưa có quyền đọc số điện thoại.');
      }
    });
  }

  Future<void> _saveRules(GuardStatus status, List<BlockRule> rules) async {
    await _run(() async {
      await _api.saveRules(rules);
      await _load(silent: true);
    });
  }

  Future<void> _toggleRule(GuardStatus status, BlockRule rule, bool value) async {
    final rules = _replaceRule(
      <BlockRule>[...status.rules],
      rule.copyWith(enabled: value),
    );
    await _saveRules(status, rules);
  }

  Future<void> _openRuleDialog({GuardStatus? status, BlockRule? existing}) async {
    final isEdit = existing != null;
    final initial = existing ?? _blankRule();

    // Controller do _RuleDialog tự quản lý và dispose trong State.dispose(),
    // tuyệt đối không dispose ở đây ngay sau await showDialog: dialog vẫn
    // đang chạy animation đóng, TextField còn dùng controller sẽ crash.
    final updated = await showDialog<BlockRule>(
      context: context,
      builder: (_) => _RuleDialog(initial: initial, isEdit: isEdit),
    );
    if (updated == null || !mounted) return;

    var rules = <BlockRule>[...status?.rules ?? _status?.rules ?? const []];
    if (isEdit) {
      rules = _replaceRule(rules, updated);
    } else {
      rules.add(updated);
    }
    await _saveRules(_status ?? status!, rules);
  }

  BlockRule _blankRule() {
    final nextId = DateTime.now().millisecondsSinceEpoch.toString();
    return BlockRule(id: nextId, label: '', prefix: '', digits: 11);
  }

  List<BlockRule> _replaceRule(List<BlockRule> rules, BlockRule updated) {
    return rules.map((r) => r.id == updated.id ? updated : r).toList();
  }

  Future<void> _deleteRule(GuardStatus status, BlockRule rule) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Xoá quy tắc?'),
          content: Text('Xoá "${rule.label}" (${rule.summary})?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Huỷ'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Xoá'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    final rules = <BlockRule>[...status.rules]..removeWhere((r) => r.id == rule.id);
    await _saveRules(status, rules);
  }

  Future<void> _addException(GuardStatus status, BlockRule rule) async {
    // Controller do _ExceptionDialog tự quản lý, xem lưu ý ở _openRuleDialog.
    final number = await showDialog<String>(
      context: context,
      builder: (_) => _ExceptionDialog(rule: rule),
    );
    if (number == null || !mounted) return;
    final rules = _replaceRule(
      <BlockRule>[...status.rules],
      rule.copyWith(allowlist: <String>{...rule.allowlist, number}),
    );
    await _saveRules(status, rules);
  }

  Future<void> _removeException(
    GuardStatus status,
    BlockRule rule,
    String number,
  ) async {
    final rules = _replaceRule(
      <BlockRule>[...status.rules],
      rule.copyWith(allowlist: <String>{...rule.allowlist}..remove(number)),
    );
    await _saveRules(status, rules);
  }

  Future<void> _addPrefixWhitelist(
    GuardStatus status,
    BlockRule rule,
  ) async {
    // Controller do _PrefixWhitelistDialog tự quản lý, xem lưu ý ở _openRuleDialog.
    final prefix = await showDialog<String>(
      context: context,
      builder: (_) => _PrefixWhitelistDialog(rule: rule),
    );
    if (prefix == null || !mounted) return;
    final rules = _replaceRule(
      <BlockRule>[...status.rules],
      rule.copyWith(
        prefixAllowlist: <String>{...rule.prefixAllowlist, prefix},
      ),
    );
    await _saveRules(status, rules);
  }

  Future<void> _removePrefixWhitelist(
    GuardStatus status,
    BlockRule rule,
    String prefix,
  ) async {
    final rules = _replaceRule(
      <BlockRule>[...status.rules],
      rule.copyWith(
        prefixAllowlist: <String>{...rule.prefixAllowlist}..remove(prefix),
      ),
    );
    await _saveRules(status, rules);
  }

  Future<void> _clearLog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Xoá nhật ký?'),
          content: const Text('Toàn bộ danh sách cuộc gọi đã chặn sẽ bị xoá.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Huỷ'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Xoá'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    await _run(() async {
      await _api.clearLog();
      await _load(silent: true);
    });
  }

  void _setTestNumber(String value) {
    _testController.text = value;
    setState(() => _testNumber = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.phone_disabled_rounded,
                size: 22,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Chặn 028',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _busy ? null : () => _load(),
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _buildBody(theme),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_error != null && _status == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 44,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }

    final status = _status;
    if (status == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              if (!status.supported) _unsupportedBanner(theme),
              _header(theme, status),
              if (status.supported && !status.roleHeld) _rolePanel(theme),
              if (status.supported &&
                  status.roleHeld &&
                  !status.callLogGranted)
                _callLogPanel(theme),
              const SizedBox(height: 16),
              _rulesPanel(theme, status),
              const SizedBox(height: 16),
              if (status.supported) _testPanel(theme, status),
              if (status.supported) const SizedBox(height: 16),
              _logPanel(theme, status),
              const SizedBox(height: 20),
              _footer(theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _unsupportedBanner(ThemeData theme) {
    return _Panel(
      tint: _warning.withValues(alpha: 0.1),
      borderColor: _warning.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, color: _warning),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Tính năng chặn cuộc gọi chỉ hoạt động trên Android 7.0 trở lên. '
              'Trên nền tảng khác, ứng dụng chỉ hiển thị giao diện.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(ThemeData theme, GuardStatus status) {
    final active = status.active;
    final enabledCount = status.rules.where((r) => r.enabled).length;
    final totalCount = status.rules.length;
    final color = active ? _safe : _warning;
    final title = active ? 'Đang bảo vệ' : 'Chưa bảo vệ';
    final subtitle = !status.supported
        ? 'Thiết bị không hỗ trợ chặn cuộc gọi.'
        : !status.roleHeld
        ? 'Cấp quyền chặn cuộc gọi để bắt đầu.'
        : totalCount == 0
        ? 'Chưa có quy tắc nào. Thêm quy tắc chặn (ví dụ: 028, 11 số).'
        : enabledCount == 0
        ? 'Tất cả quy tắc đang tắt.'
        : '$enabledCount/$totalCount quy tắc đang bật. '
              'Cuộc gọi khớp quy tắc sẽ bị từ chối trước khi đổ chuông.';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.2),
            theme.colorScheme.surface.withValues(alpha: 0.2),
          ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.18),
            ),
            child: Icon(
              active ? Icons.shield_rounded : Icons.shield_outlined,
              color: color,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (_busy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  Widget _rolePanel(ThemeData theme) {
    final available = _status?.roleAvailable ?? false;
    return _Panel(
      tint: _warning.withValues(alpha: 0.08),
      borderColor: _warning.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.admin_panel_settings_rounded, color: _warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Cần cấp quyền chặn cuộc gọi',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            available
                ? 'Android cần bạn cho phép ứng dụng giữ vai trò “Chặn cuộc gọi”. '
                      'Sau khi cấp, mọi cuộc gọi đến sẽ được kiểm tra tự động, '
                      'không cần mở ứng dụng.'
                : 'Thiết bị không có màn hình cấp vai trò (Android 9 trở xuống). '
                      'Dịch vụ chặn đã được khai báo sẵn; hãy thử gọi đến để kiểm tra.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (available)
                FilledButton.icon(
                  onPressed: _busy ? null : _requestRole,
                  icon: const Icon(Icons.verified_user_rounded),
                  label: const Text('Cấp quyền ngay'),
                ),
              TextButton.icon(
                onPressed: _busy ? null : _api.openAppSettings,
                icon: const Icon(Icons.settings_rounded),
                label: const Text('Mở cài đặt ứng dụng'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _callLogPanel(ThemeData theme) {
    return _Panel(
      tint: _warning.withValues(alpha: 0.08),
      borderColor: _warning.withValues(alpha: 0.32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.visibility_off_rounded, color: _warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Chưa đọc được số điện thoại',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Một số máy chỉ gửi số điện thoại khi ứng dụng có quyền '
            '“Nhật ký cuộc gọi”. Cấp quyền để việc chặn chính xác hơn.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _requestCallLog,
            icon: const Icon(Icons.phone_callback_rounded),
            label: const Text('Cấp quyền đọc số'),
          ),
        ],
      ),
    );
  }

  Widget _rulesPanel(ThemeData theme, GuardStatus status) {
    final rules = status.rules;

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _panelIcon(theme, Icons.rule_rounded),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Quy tắc chặn',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: status.supported && !_busy
                    ? () => _openRuleDialog(status: status)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Thêm quy tắc'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Mỗi quy tắc kiểm tra số điện thoại đến bắt đầu bằng tiền tố '
            'và có đúng số chữ số quy định. Ngoại lệ và đầu số whitelist '
            'được ưu tiên: thuộc whitelist thì không bị chặn.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (rules.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.add_road_rounded,
                      size: 34,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Chưa có quy tắc nào.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Thêm quy tắc đầu tiên, ví dụ: 028 / 11 chữ số.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...rules.map((rule) => _ruleRow(theme, status, rule)),
          if (!status.supported)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Không thể lưu thay đổi trên nền tảng này.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: _warning,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ruleRow(ThemeData theme, GuardStatus status, BlockRule rule) {
    final exceptions = rule.allowlist.toList()..sort();
    final prefixWhitelist = rule.prefixAllowlist.toList()..sort();
    final isEnabled = rule.enabled;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.3,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          rule.label.isNotEmpty ? rule.label : rule.prefix,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isEnabled
                                ? _safe.withValues(alpha: 0.15)
                                : theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isEnabled ? 'Bật' : 'Tắt',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isEnabled ? _safe : _warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${rule.summary} · ${exceptions.length} ngoại lệ · '
                      '${prefixWhitelist.length} đầu số whitelist',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: isEnabled,
                onChanged: status.supported && !_busy
                    ? (value) => _toggleRule(status, rule, value)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: status.supported && !_busy
                    ? () => _openRuleDialog(status: status, existing: rule)
                    : null,
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: const Text('Sửa'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: status.supported && !_busy
                    ? () => _deleteRule(status, rule)
                    : null,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Xoá'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
              ),
              const Spacer(),
              if (exceptions.isNotEmpty)
                Tooltip(
                  message: 'Ngoại lệ: ${exceptions.join(', ')}',
                  child: OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.block_rounded, size: 18),
                    label: const Text('Ngoại lệ'),
                  ),
                ),
            ],
          ),
          if (exceptions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final number in exceptions)
                  InputChip(
                    label: Text(number),
                    onDeleted: status.supported && !_busy
                        ? () => _removeException(status, rule, number)
                        : null,
                    deleteIcon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Thêm ngoại lệ'),
                  onPressed: status.supported && !_busy
                      ? () => _addException(status, rule)
                      : null,
                ),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: status.supported && !_busy
                      ? () => _addException(status, rule)
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Thêm số ngoại lệ'),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Đầu số whitelist',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: status.supported && !_busy
                    ? () => _addPrefixWhitelist(status, rule)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Thêm whitelist'),
              ),
            ],
          ),
          Text(
            'Số bắt đầu bằng đầu số này (ví dụ 02873 của FPT, '
            '028228 của Viettel) sẽ không bị chặn dù khớp quy tắc.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (prefixWhitelist.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final prefix in prefixWhitelist)
                  InputChip(
                    label: Text('$prefix…'),
                    onDeleted: status.supported && !_busy
                        ? () =>
                            _removePrefixWhitelist(status, rule, prefix)
                        : null,
                    deleteIcon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _testPanel(ThemeData theme, GuardStatus status) {
    final check = evaluateNumber(_testNumber, status.rules);
    final hasInput = check.normalized.isNotEmpty;
    final verdictColor = check.blocked ? _danger : _safe;

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _panelIcon(theme, Icons.science_rounded),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Thử số điện thoại',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Kiểm tra xem một số có bị chặn bởi quy tắc nào hay không. '
            'Kết quả chỉ mang tính mô phỏng.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('callGuardTestField'),
            controller: _testController,
            keyboardType: TextInputType.phone,
            onChanged: (value) => setState(() => _testNumber = value),
            decoration: InputDecoration(
              labelText: 'Nhập số cần kiểm tra',
              hintText: '028 1234 5678',
              prefixIcon: const Icon(Icons.phone_rounded),
              suffixIcon: _testNumber.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _testController.clear();
                        setState(() => _testNumber = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'Xoá',
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                label: const Text('028 1234 5678'),
                onPressed: () => _setTestNumber('02812345678'),
              ),
              ActionChip(
                avatar: const Icon(Icons.check_rounded, size: 16),
                label: const Text('0912 345 678'),
                onPressed: () => _setTestNumber('0912345678'),
              ),
              ActionChip(
                avatar: const Icon(Icons.label_rounded, size: 16),
                label: const Text('027 1234 5678'),
                onPressed: () => _setTestNumber('02712345678'),
              ),
            ],
          ),
          if (hasInput) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: verdictColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: verdictColor.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    check.blocked
                        ? Icons.block_rounded
                        : Icons.check_circle_rounded,
                    color: verdictColor,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          check.blocked ? 'SẼ BỊ CHẶN' : 'KHÔNG CHẶN',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: verdictColor,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _reasonText(check),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Chuẩn hoá: ${check.normalized} · '
                          '${check.digitCount} chữ số',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _reasonText(NumberCheck check) {
    switch (check.reason) {
      case CheckReason.blocked:
        final rule = check.matchedRule;
        return 'Khớp quy tắc "${rule?.label ?? rule?.prefix ?? ''}" '
            '(bắt đầu bằng ${rule?.prefix}, đủ ${rule?.digits} chữ số).';
      case CheckReason.disabled:
        return 'Tất cả quy tắc chặn đang tắt.';
      case CheckReason.allowlisted:
        return 'Số này nằm trong danh sách ngoại lệ của quy tắc khớp.';
      case CheckReason.whitelistedPrefix:
        final rule = check.matchedRule;
        return 'Thuộc đầu số whitelist ${check.whitelistPrefix ?? ''} '
            'của quy tắc "${rule?.label ?? rule?.prefix ?? ''}" '
            'nên không bị chặn.';
      case CheckReason.wrongPrefix:
        return 'Không khớp tiền tố của bất kỳ quy tắc nào.';
      case CheckReason.wrongLength:
        return 'Khớp tiền tố nhưng số chữ số không phù hợp.';
      case CheckReason.empty:
        return '';
      case CheckReason.noRules:
        return 'Chưa có quy tắc nào.';
    }
  }

  Widget _logPanel(ThemeData theme, GuardStatus status) {
    final log = status.log;
    final visible = log.take(20).toList();

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _panelIcon(theme, Icons.receipt_long_rounded),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Nhật ký chặn',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (log.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${log.length}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: _danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (log.isNotEmpty)
                IconButton(
                  onPressed: _busy ? null : _clearLog,
                  tooltip: 'Xoá nhật ký',
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (log.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.phone_in_talk_rounded,
                      size: 34,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Chưa chặn cuộc gọi nào.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0) const Divider(height: 18),
              _logRow(theme, visible[i]),
            ],
            if (log.length > visible.length)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Còn ${log.length - visible.length} cuộc gọi cũ hơn.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _logRow(ThemeData theme, BlockedCall call) {
    final primary = call.normalized.isEmpty ? call.number : call.normalized;
    final showRaw = call.number.isNotEmpty && call.number != call.normalized;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _danger.withValues(alpha: 0.12),
          ),
          child: const Icon(
            Icons.phone_disabled_rounded,
            color: _danger,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      primary,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      call.ruleDisplay,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _danger,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                [
                  _formatTime(call.time),
                  if (showRaw) 'gốc: ${call.number}',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Đã chặn',
          style: theme.textTheme.labelSmall?.copyWith(
            color: _danger,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _footer(ThemeData theme) {
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lưu ý',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Số cố định thật (TP.HCM 028, các tỉnh 027...) cũng có dạng tiền tố '
            '+ 8 số = 11 chữ số. Nếu không muốn chặn nhầm nhà mạng, hãy thêm '
            'đầu số của họ vào whitelist (ví dụ 02873 của FPT, 028228 của '
            'Viettel) hoặc thêm từng số vào ngoại lệ. Ứng dụng dùng '
            'CallScreeningService của Android, không chạy nền và không đọc '
            'nội dung cuộc gọi. Cuộc gọi đi không bị ảnh hưởng.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _panelIcon(ThemeData theme, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: theme.colorScheme.primary),
    );
  }

  String _formatTime(DateTime time) {
    final local = time.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$hour:$minute · $day/$month/${local.year}';
  }
}

/// Dialog thêm/sửa quy tắc. Tự sở hữu TextEditingController và dispose
/// trong State.dispose() — tức là sau khi cây widget đã unmount hẳn,
/// tránh lỗi "used after being disposed" và assert _dependents.isEmpty.
class _RuleDialog extends StatefulWidget {
  const _RuleDialog({required this.initial, required this.isEdit});

  final BlockRule initial;
  final bool isEdit;

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  late final TextEditingController _labelController;
  late final TextEditingController _prefixController;
  late final TextEditingController _digitsController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.initial.label);
    _prefixController = TextEditingController(text: widget.initial.prefix);
    _digitsController =
        TextEditingController(text: '${widget.initial.digits}');
  }

  @override
  void dispose() {
    _labelController.dispose();
    _prefixController.dispose();
    _digitsController.dispose();
    super.dispose();
  }

  void _submit() {
    final label = _labelController.text.trim();
    final prefix = _prefixController.text.trim();
    final digits = int.tryParse(_digitsController.text.trim()) ?? 0;
    if (label.isEmpty) {
      setState(() => _error = 'Nhập tên quy tắc.');
      return;
    }
    if (prefix.isEmpty) {
      setState(() => _error = 'Nhập tiền tố, ví dụ 028.');
      return;
    }
    if (digits < 2 || digits > 15) {
      setState(() => _error = 'Số chữ số phải từ 2 đến 15.');
      return;
    }
    Navigator.of(context).pop(
      widget.initial.copyWith(label: label, prefix: prefix, digits: digits),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isEdit ? 'Sửa quy tắc' : 'Thêm quy tắc mới'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _labelController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Tên quy tắc',
              helperText: 'Ví dụ: 028 TP.HCM, 027...',
              counterText: '',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _prefixController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Tiền tố',
              helperText: 'Ví dụ: 028 hoặc 027',
              counterText: '',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _digitsController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 2,
            decoration: const InputDecoration(
              labelText: 'Số chữ số',
              helperText: '11 cho số cố định, 10 cho di động',
              counterText: '',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Huỷ'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Lưu')),
      ],
    );
  }
}

/// Dialog thêm số ngoại lệ. Tự sở hữu TextEditingController, xem lưu ý
/// ở [_RuleDialog].
class _ExceptionDialog extends StatefulWidget {
  const _ExceptionDialog({required this.rule});

  final BlockRule rule;

  @override
  State<_ExceptionDialog> createState() => _ExceptionDialogState();
}

class _ExceptionDialogState extends State<_ExceptionDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final normalized = normalizePhoneNumber(_controller.text);
    if (normalized.isEmpty) {
      setState(() => _error = 'Nhập số điện thoại hợp lệ.');
      return;
    }
    Navigator.of(context).pop(normalized);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Thêm ngoại lệ cho "${widget.rule.label}"'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Số được phép gọi đến',
              helperText: 'Khớp đúng số sau khi bỏ khoảng trắng',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Huỷ'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Thêm')),
      ],
    );
  }
}

/// Dialog thêm đầu số whitelist cho một quy tắc. Tự sở hữu
/// TextEditingController, xem lưu ý ở [_RuleDialog].
class _PrefixWhitelistDialog extends StatefulWidget {
  const _PrefixWhitelistDialog({required this.rule});

  final BlockRule rule;

  @override
  State<_PrefixWhitelistDialog> createState() => _PrefixWhitelistDialogState();
}

class _PrefixWhitelistDialogState extends State<_PrefixWhitelistDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final digits = _controller.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      setState(() => _error = 'Nhập đầu số hợp lệ, ví dụ 02873.');
      return;
    }
    if (!digits.startsWith(widget.rule.prefix)) {
      setState(
        () => _error = 'Đầu số phải bắt đầu bằng ${widget.rule.prefix}.',
      );
      return;
    }
    if (digits.length > widget.rule.digits) {
      setState(
        () => _error =
            'Đầu số không dài hơn ${widget.rule.digits} chữ số của quy tắc.',
      );
      return;
    }
    if (widget.rule.prefixAllowlist.contains(digits)) {
      setState(() => _error = 'Đầu số này đã có trong whitelist.');
      return;
    }
    Navigator.of(context).pop(digits);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Thêm whitelist cho "${widget.rule.label}"'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 11,
            decoration: InputDecoration(
              labelText: 'Đầu số được phép',
              helperText:
                  'Ví dụ: 02873 (FPT), 028228 (Viettel) — '
                  'phải bắt đầu bằng ${widget.rule.prefix}',
              counterText: '',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Huỷ'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Thêm')),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.tint, this.borderColor});

  final Widget child;
  final Color? tint;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tint ?? theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: borderColor ?? theme.colorScheme.outlineVariant,
        ),
      ),
      child: child,
    );
  }
}
