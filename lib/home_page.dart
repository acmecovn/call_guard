import 'package:material_ui/material_ui.dart';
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

  Future<void> _toggleRule(GuardStatus status, bool value) async {
    await _run(() async {
      await _api.saveRule(status.rule.copyWith(enabled: value));
      await _load(silent: true);
    });
  }

  Future<void> _editRule(GuardStatus status) async {
    final prefixController = TextEditingController(text: status.rule.prefix);
    final digitsController = TextEditingController(
      text: '${status.rule.digits}',
    );
    String? error;

    final updated = await showDialog<BlockRule>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Chỉnh sửa quy tắc'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: prefixController,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Tiền tố',
                      helperText: 'Ví dụ: 028',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: digitsController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 2,
                    decoration: const InputDecoration(
                      labelText: 'Số chữ số',
                      helperText: 'Số cần chặn: 11',
                      counterText: '',
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          error!,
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
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Huỷ'),
                ),
                FilledButton(
                  onPressed: () {
                    final prefix = prefixController.text.trim();
                    final digits =
                        int.tryParse(digitsController.text.trim()) ?? 0;
                    if (prefix.isEmpty) {
                      setDialogState(
                        () => error = 'Nhập tiền tố, ví dụ 028.',
                      );
                      return;
                    }
                    if (digits < 2 || digits > 15) {
                      setDialogState(
                        () => error = 'Số chữ số phải từ 2 đến 15.',
                      );
                      return;
                    }
                    Navigator.of(
                      dialogContext,
                    ).pop(status.rule.copyWith(prefix: prefix, digits: digits));
                  },
                  child: const Text('Lưu'),
                ),
              ],
            );
          },
        );
      },
    );

    prefixController.dispose();
    digitsController.dispose();
    if (updated == null) return;
    await _run(() async {
      await _api.saveRule(updated);
      await _load(silent: true);
    });
  }

  Future<void> _addException(GuardStatus status) async {
    final controller = TextEditingController();
    String? error;

    final number = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Thêm số ngoại lệ'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Số được phép gọi đến',
                      helperText: 'Khớp đúng số sau khi bỏ khoảng trắng',
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          error!,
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
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Huỷ'),
                ),
                FilledButton(
                  onPressed: () {
                    final normalized = normalizePhoneNumber(controller.text);
                    if (normalized.isEmpty) {
                      setDialogState(
                        () => error = 'Nhập số điện thoại hợp lệ.',
                      );
                      return;
                    }
                    Navigator.of(dialogContext).pop(normalized);
                  },
                  child: const Text('Thêm'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
    if (number == null) return;
    final updated = status.rule.copyWith(
      allowlist: <String>{...status.rule.allowlist, number},
    );
    await _run(() async {
      await _api.saveRule(updated);
      await _load(silent: true);
    });
  }

  Future<void> _removeException(GuardStatus status, String number) async {
    final updated = status.rule.copyWith(
      allowlist: <String>{...status.rule.allowlist}..remove(number),
    );
    await _run(() async {
      await _api.saveRule(updated);
      await _load(silent: true);
    });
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
              _rulePanel(theme, status),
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
    final color = active ? _safe : _warning;
    final title = active ? 'Đang bảo vệ' : 'Chưa bảo vệ';
    final subtitle = !status.supported
        ? 'Thiết bị không hỗ trợ chặn cuộc gọi.'
        : !status.roleHeld
        ? 'Cấp quyền chặn cuộc gọi để bắt đầu.'
        : !status.rule.enabled
        ? 'Tính năng chặn đang tắt.'
        : 'Tự động chặn số ${status.rule.prefix} có '
              '${status.rule.digits} chữ số.';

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
              const Icon(
                Icons.admin_panel_settings_rounded,
                color: _warning,
              ),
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

  Widget _rulePanel(ThemeData theme, GuardStatus status) {
    final rule = status.rule;
    final exceptions = rule.allowlist.toList()..sort();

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
              Switch.adaptive(
                value: rule.enabled,
                onChanged: status.supported && !_busy
                    ? (value) => _toggleRule(status, value)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Cuộc gọi đến bắt đầu bằng ${rule.prefix} và có đúng '
            '${rule.digits} chữ số sẽ bị từ chối.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _statTile(theme, 'Tiền tố', rule.prefix),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _statTile(theme, 'Độ dài', '${rule.digits} số'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: status.supported && !_busy
                  ? () => _editRule(status)
                  : null,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Chỉnh sửa quy tắc'),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Số ngoại lệ (không chặn)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: status.supported && !_busy
                    ? () => _addException(status)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Thêm'),
              ),
            ],
          ),
          if (exceptions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Chưa có số ngoại lệ. Thêm số cố định 028 thật nếu bạn '
                'không muốn chặn nhầm.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final number in exceptions)
                  InputChip(
                    label: Text(number),
                    onDeleted: status.supported && !_busy
                        ? () => _removeException(status, number)
                        : null,
                  ),
              ],
            ),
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

  Widget _testPanel(ThemeData theme, GuardStatus status) {
    final check = evaluateNumber(_testNumber, status.rule);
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
            'Kiểm tra trước xem một số có bị chặn hay không. '
            'Kết quả chỉ mang tính mô phỏng, không gọi điện.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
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
                          _reasonText(check, status.rule),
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

  String _reasonText(NumberCheck check, BlockRule rule) {
    switch (check.reason) {
      case CheckReason.blocked:
        return 'Khớp quy tắc: bắt đầu bằng ${rule.prefix} và đủ '
            '${rule.digits} chữ số.';
      case CheckReason.disabled:
        return 'Tính năng chặn đang tắt nên số này vẫn gọi vào được.';
      case CheckReason.allowlisted:
        return 'Số này nằm trong danh sách ngoại lệ.';
      case CheckReason.wrongPrefix:
        return 'Không bắt đầu bằng ${rule.prefix}.';
      case CheckReason.wrongLength:
        return 'Số có ${check.digitCount} chữ số, quy tắc cần '
            '${rule.digits} chữ số.';
      case CheckReason.empty:
        return '';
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
              Text(
                primary,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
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
            'Số cố định thật của TP.HCM cũng có dạng 028 + 8 số (11 chữ số). '
            'Nếu không muốn chặn nhầm, hãy thêm số đó vào danh sách ngoại lệ. '
            'Ứng dụng dùng CallScreeningService của Android, không chạy nền '
            'và không đọc nội dung cuộc gọi.',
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

  Widget _statTile(ThemeData theme, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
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
