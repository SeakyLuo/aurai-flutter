import 'choice_sheet.dart';
import 'glass_surface.dart';
import 'settings_text_field.dart';
import '../../app/ui_action.dart';
import '../../providers/balance_authorization.dart';
import '../../providers/model_balance.dart';
import 'provider_api_key_field.dart';
import 'provider_settings_draft.dart';
import 'package:flutter/material.dart';

import '../../app/glass_notice.dart';
import '../../domain/error_message.dart';
import '../../domain/model_provider.dart';
import '../../scheduling/task_unsaved_dialog.dart';
import 'chat_controller.dart';
import 'settings_appearance.dart';
import 'settings_icon.dart';

class ProviderBalanceSettingsPage extends StatefulWidget {
  const ProviderBalanceSettingsPage({
    super.key,
    required this.controller,
    required this.service,
    this.draft,
  });

  final ChatController controller;
  final ModelService service;
  final ProviderSettingsDraft? draft;

  @override
  State<ProviderBalanceSettingsPage> createState() =>
      _ProviderBalanceSettingsPageState();
}

class _ProviderBalanceSettingsPageState
    extends State<ProviderBalanceSettingsPage> {
  late final _config =
      widget.draft?.config ??
      widget.controller.modelSettings.profile(widget.service);
  late final ProviderBalanceConfig? _initial = _config.balanceConfig;
  final _token = TextEditingController();
  late final _accountInput = TextEditingController();
  String? get _enteredAccount {
    final text = _accountInput.text.trim();
    return text.isEmpty ? null : text;
  }

  BalanceCredential? _existing;
  late bool _reading = _config.usesAccountToken;

  @override
  void initState() {
    super.initState();
    _token.addListener(_changed);
    _accountInput.addListener(_changed);
    if (_reading) _readCredential();
  }

  void _changed() => setState(() {});

  Future<void> _readCredential() async {
    await runUiAction(context, () async {
      final edit = widget.draft?.balanceEdit;
      _existing = edit != null && edit.scope.matches(_config)
          ? edit.value
          : await BalanceAuthorization(_config).read();
    });
    if (!mounted) return;
    setState(() {
      _reading = false;
      _restoreCredentials();
    });
  }

  bool get _sameScope =>
      _value('url') == _initial?.url &&
      _value('accountHeader') == _initial?.accountHeader;
  bool get _hasToken => _sameScope && _existing != null;
  String? get _profile =>
      _enteredAccount ?? (_hasToken ? _existing?.account : null);

  late int _visibilityRevision = 0;
  void _restoreCredentials() {
    _visibilityRevision++;
    _accountInput.text = _sameScope ? _existing?.account ?? '' : '';
    _token.text = _sameScope ? _existing?.token ?? '' : '';
  }

  bool get _credentialsChanged =>
      (_enteredAccount != null &&
          _enteredAccount != (_hasToken ? _existing?.account : null)) ||
      (_token.text.trim().isNotEmpty &&
          _token.text.trim() != (_hasToken ? _existing?.token : null));

  late final Map<String, String> _initialValues = {
    'accountHeader': _initial?.accountHeader ?? '',
    'accountPath': _initial?.accountPath ?? '',
    'unitsPerCurrency': (_initial?.unitsPerCurrency ?? 1).toString(),
    'url': _initial?.url ?? '',
    'itemsPath': _initial?.itemsPath ?? '',
    'availablePath': _initial?.availablePath ?? '',
    'successPath': _initial?.successPath ?? '',
    'successValue': _initial?.successValue ?? 'true',
    'currencyPath': _initial?.currencyPath ?? '',
    'currency': _initial?.currency ?? '',
    'totalPath': _initial?.totalPath ?? '',
    'toppedUpPath': _initial?.toppedUpPath ?? '',
    'grantedPath': _initial?.grantedPath ?? '',
    'grantedLabel': _initial?.grantedLabel ?? '赠金',
    'topUpUrl': _initial?.topUpUrl ?? '',
  };
  late final _fields = _initialValues.map(
    (name, text) => MapEntry(name, TextEditingController(text: text)),
  );
  late bool _separateToken = _initial?.separateToken ?? false;
  bool _saving = false;
  bool _allowPop = false;

  String _value(String name) => _fields[name]!.text.trim();

  bool get _dirty =>
      (_separateToken && _credentialsChanged) ||
      _separateToken != (_initial?.separateToken ?? false) ||
      _initialValues.entries.any((entry) {
        if (!_separateToken &&
            (entry.key == 'accountHeader' || entry.key == 'accountPath'))
          return false;
        return _value(entry.key) != entry.value;
      });

  @override
  void dispose() {
    _accountInput.dispose();
    _token.dispose();
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _saveBalance(ProviderBalanceConfig value) async {
    final draft = widget.draft;
    final candidate = _config.copyWith(
      details: ProviderDetails(
        name: _config.displayName,
        website: _config.website,
        protocol: _config.protocol,
        speechApi: _config.speechApi,
        balance: value,
      ),
    );

    final scope = value.separateToken ? BalanceAuthorization(candidate) : null;
    BalanceCredential? credential;
    if (scope != null) {
      final token = _token.text.trim().isEmpty && _hasToken
          ? _existing!.token
          : _token.text.trim();
      if (_credentialsChanged) {
        if (token == _config.apiKey || !RegExp(r'^[!-~]+$').hasMatch(token)) {
          throw const ModelProviderException('请填写独立访问令牌');
        }
        final account = value.accountHeader.isEmpty ? null : _profile;
        if (value.accountHeader.isNotEmpty && account == null) {
          throw ArgumentError('请填写账号信息', 'account');
        }
        if (account != null &&
            (account == _config.apiKey ||
                !RegExp(r'^[A-Za-z0-9_.@+-]+$').hasMatch(account))) {
          throw ArgumentError('请检查账号信息', 'account');
        }
        credential = (account: account, token: token);
        await ModelBalanceClient().query(candidate, credential);
        if (!mounted) return;
      }
    }
    final change = scope != null && credential != null
        ? (scope: scope, value: credential)
        : null;
    if (draft != null) {
      draft.updateDetails({'balance': value.toJson()});
      draft.balanceEdit =
          change ?? (scope != null && _sameScope ? draft.balanceEdit : null);
    } else {
      await widget.controller.saveProviderBalanceConfig(widget.service, value);
      if (change != null) await change.scope.apply(change.value);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final value = _balanceConfig(_config, _separateToken, _value);
      await _saveBalance(value);
      if (!mounted) return;
      if (widget.draft == null) _notice('账户余额设置已保存', kind: ToastKind.success);
      setState(() => _allowPop = true);
      Navigator.pop(context, widget.draft == null ? true : null);
    } on Object catch (error) {
      if (!mounted) return;
      if (error is ArgumentError && _anchors.containsKey(error.name)) {
        _notice(error.message.toString(), kind: ToastKind.error);
        _reveal(error.name!);
        return;
      }

      if (error is ModelProviderException && _separateToken) _reveal('token');
      _notice(errorMessage(error), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _canReset =>
      _dirty ||
      (_hasToken &&
          (_token.text != _existing!.token ||
              _accountInput.text != (_existing!.account ?? '')));

  void _reset() {
    setState(() {
      for (final entry in _fields.entries) {
        entry.value.text = _initialValues[entry.key]!;
      }
      _separateToken = _initial?.separateToken ?? false;
      _restoreCredentials();
    });
  }

  Future<void> _leave() async {
    if (_saving) return;
    if (!_dirty) {
      setState(() => _allowPop = true);
      Navigator.pop(context);
      return;
    }
    final action = await showDialog<String>(
      context: context,
      builder: (_) => const TaskUnsavedDialog(description: '账户余额设置还有未保存的修改。'),
    );
    if (!mounted) return;
    if (action == 'save') {
      await _save();
    } else if (action == 'discard') {
      setState(() => _allowPop = true);
      Navigator.pop(context);
    }
  }

  void _notice(String message, {ToastKind kind = ToastKind.info}) =>
      ScaffoldMessenger.of(
        context,
      ).showToast(SnackBar(content: Text(message)), kind: kind);

  late final _anchors = {
    for (final name in [..._fields.keys, 'account', 'token']) name: GlobalKey(),
  };

  void _reveal(String name) {
    final target = _anchors[name]?.currentContext;
    if (target != null) Scrollable.ensureVisible(target, alignment: .32);
  }

  Widget _section(String title, SettingsIconType icon) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 18, 14),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: dark ? .2 : .13),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: SizedBox.square(
                  dimension: 22,
                  child: SettingsIcon(
                    type: icon,
                    color: Color.lerp(
                      colors.onSurface,
                      colors.primary,
                      dark ? .65 : .52,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(String name, String label, String hint) => Padding(
    key: _anchors[name],
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsFieldLabel(label),
        TextField(
          controller: _fields[name],
          maxLines: name == "url" || name == "topUpUrl" ? null : 1,
          enabled: !_saving,
          onChanged: (_) => setState(() {
            if (name == 'url' || name == 'accountHeader') {
              _restoreCredentials();
            }
          }),
          keyboardType: name.endsWith('Url') || name == 'url'
              ? TextInputType.url
              : TextInputType.text,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 16),
          decoration: settingsTextFieldDecoration(context, hint: hint),
        ),
      ],
    ),
  );

  Future<void> _chooseAuthorization() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final selected = await showChoiceSheet<bool>(
      context,
      title: '授权方式',
      selected: _separateToken,
      allowSearch: false,
      choices: const [
        (value: false, label: '供应商 API 密钥'),
        (value: true, label: '独立访问令牌'),
      ],
    );
    if (mounted && selected != null) setState(() => _separateToken = selected);
  }

  Widget _credential(
    String name,
    String label,
    TextEditingController controller,
  ) => Padding(
    key: _anchors[name],
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsFieldLabel(name == 'token' ? '访问令牌（本机明文保存）' : label),
        ProviderApiKeyField(
          key: ValueKey((name, _visibilityRevision)),
          controller: controller,
          enabled: !_saving,
          credentialLabel: label,
          decoration: settingsTextFieldDecoration(
            context,
            hint: _hasToken ? '留空保持不变' : '输入$label',
          ),
        ),
      ],
    ),
  );

  List<Widget> _credentials() {
    if (_reading) return [const LinearProgressIndicator()];
    return [
      if (_existing != null && !_sameScope)
        const SettingsFieldLabel('查询地址或请求头已更改，请重新授权'),
      if (_value('accountHeader').isNotEmpty)
        _credential('account', '账号', _accountInput),
      _credential('token', '访问令牌', _token),
    ];
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowPop,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      extendBodyBehindAppBar: true,
      appBar: SettingsAppBar(
        title: '账户余额设置',
        onBack: _leave,
        actions: [
          SettingsGlassActionSurface(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoundAction(
                  label: '重置未保存的修改',
                  icon: Icons.restore_rounded,
                  iconWidget: const SettingsIcon(type: SettingsIconType.reset),
                  onPressed: _saving || _reading || !_canReset ? null : _reset,
                ),
                SizedBox(
                  height: 18,
                  child: VerticalDivider(
                    width: 1,
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                RoundAction(
                  label: widget.draft == null ? '保存' : '完成',
                  icon: Icons.check_rounded,
                  iconWidget: const SettingsIcon(type: SettingsIconType.check),
                  onPressed: _saving || _reading || !_dirty ? null : _save,
                ),
              ],
            ),
          ),
        ],
      ),
      body: SettingsPageBody(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: settingsPagePadding(
                context,
                const EdgeInsets.fromLTRB(16, 20, 16, 32),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field('url', '余额查询地址', 'https://example.com/user/balance'),
                  const SettingsFieldLabel('授权方式'),
                  Material(
                    color: settingsFieldColor(context),
                    borderRadius: BorderRadius.circular(26),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      minTileHeight: settingsCardHeight,
                      contentPadding: settingsCardPadding,
                      title: Text(_separateToken ? '独立访问令牌' : '供应商 API 密钥'),
                      trailing: const SettingsIcon(
                        type: SettingsIconType.chevronDown,
                      ),
                      onTap: _saving || _reading ? null : _chooseAuthorization,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_separateToken) ...[
                    ..._credentials(),
                    _field('accountHeader', '账号请求头名称', '选填，需要账号时填写'),
                    _field('accountPath', '账号校验字段', '选填，例如 data.id'),
                  ],
                  _section('余额解析', SettingsIconType.coins),
                  _field('totalPath', '可用余额字段', '例如 data.available_balance'),
                  _field('currency', '固定币种', '例如 CNY，使用币种字段时留空'),
                  _field('currencyPath', '币种字段', '固定币种时留空'),
                  _field('unitsPerCurrency', '每单位货币对应的额度', '直接返回金额时填 1'),
                  _field('itemsPath', '余额列表字段', '单条余额留空，例如 balance_infos'),
                  _section('余额明细与充值', SettingsIconType.balance),
                  _field('toppedUpPath', '充值余额字段', '选填，例如 data.cash_balance'),
                  _field('grantedPath', '赠送余额字段', '选填，例如 data.voucher_balance'),
                  _field('grantedLabel', '赠送余额名称', '例如赠金或代金券'),
                  _field('topUpUrl', '充值页面地址', '选填，默认使用供应商控制台'),
                  _section('查询状态', SettingsIconType.taskList),
                  _field('availablePath', '可调用状态字段', '选填，例如 is_available'),
                  _field('successPath', '请求成功字段', '选填，例如 success'),
                  _field('successValue', '请求成功值', '例如 true 或 0'),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

ProviderBalanceConfig _balanceConfig(
  ModelConfig config,
  bool separateToken,
  String Function(String) readField,
) {
  if (readField('url').isEmpty) throw ArgumentError('请填写余额查询地址', 'url');
  final units = num.tryParse(readField('unitsPerCurrency'));
  if (units == null || !units.isFinite || units <= 0) {
    throw ArgumentError('请填写大于零的金额换算比例', 'unitsPerCurrency');
  }
  final value = ProviderBalanceConfig(
    url: readField('url'),
    separateToken: separateToken,
    accountHeader: separateToken ? readField('accountHeader') : '',
    accountPath: separateToken ? readField('accountPath') : '',
    unitsPerCurrency: units,
    itemsPath: readField('itemsPath'),
    availablePath: readField('availablePath'),
    successPath: readField('successPath'),
    successValue: readField('successValue'),
    currencyPath: readField('currencyPath'),
    currency: readField('currency'),
    totalPath: readField('totalPath'),
    toppedUpPath: readField('toppedUpPath'),
    grantedPath: readField('grantedPath'),
    grantedLabel: readField('grantedLabel'),
    topUpUrl: readField('topUpUrl'),
  );
  validateProviderDetails(
    ProviderDetails(
      name: config.displayName,
      website: config.website,
      protocol: config.protocol,
      speechApi: config.speechApi,
      balance: value,
    ),
    config.baseUrl,
  );
  return value;
}
