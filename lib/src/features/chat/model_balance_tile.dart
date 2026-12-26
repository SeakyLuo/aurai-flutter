import 'balance_amount.dart';
import 'provider_balance_settings_page.dart';
import 'chat_controller.dart';
import '../../app/glass_notice.dart';
import '../../domain/error_message.dart';
import 'package:flutter/material.dart';

import '../../domain/model_provider.dart';
import '../../providers/model_top_up.dart';
import '../../providers/model_balance.dart';
import 'settings_appearance.dart';
import 'settings_icon.dart';

class ModelBalanceTile extends StatefulWidget {
  const ModelBalanceTile({
    super.key,
    required this.config,
    required this.controller,
    required this.onSettingsChanged,
    this.overview = false,
  });
  final ModelConfig config;
  final ChatController controller;
  final VoidCallback onSettingsChanged;
  final bool overview;

  @override
  State<ModelBalanceTile> createState() => _ModelBalanceTileState();
}

class _ModelBalanceTileState extends State<ModelBalanceTile>
    with WidgetsBindingObserver {
  final _client = ModelBalanceClient();
  BalanceResult? _balance;
  bool _loading = false;
  bool _opening = false;
  bool _awaitingReturn = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.config.isConfigured &&
        ModelBalanceClient.supports(widget.config)) {
      _query();
    }
  }

  @override
  void didUpdateWidget(ModelBalanceTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.apiKey != widget.config.apiKey ||
        oldWidget.config.baseUrl != widget.config.baseUrl ||
        oldWidget.config.service != widget.config.service ||
        oldWidget.config.balanceConfig != widget.config.balanceConfig) {
      _revision++;
      _client.close();
      _balance = null;
      _loading = false;
      _awaitingReturn = false;
      if (widget.config.isConfigured &&
          ModelBalanceClient.supports(widget.config)) {
        _query();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (_awaitingReturn ||
            (widget.config.usesAccountToken &&
                ModalRoute.isCurrentOf(context) == true))) {
      _awaitingReturn = false;
      if (!_loading &&
          widget.config.isConfigured &&
          ModelBalanceClient.supports(widget.config))
        _query();
    }
  }

  Future<void> _query() async {
    final revision = _revision;
    setState(() => _loading = true);
    try {
      final balance = await _client.load(widget.config);
      if (mounted && revision == _revision) setState(() => _balance = balance);
    } on Object catch (error) {
      if (mounted && revision == _revision) {
        setState(() => _balance = null);
        _notice(
          widget.config.usesAccountToken
              ? '余额查询失败，请检查网络或重新授权'
              : error is ModelProviderException
              ? error.message
              : errorMessage(error),
          kind: ToastKind.error,
        );
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  Future<void> _settings() async {
    final service = widget.config.service;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ProviderBalanceSettingsPage(
          controller: widget.controller,
          service: service,
        ),
      ),
    );
    if (mounted && changed == true && service == widget.config.service) {
      widget.onSettingsChanged();
    }
  }

  Future<void> _topUp() async {
    FocusScope.of(context).unfocus();
    setState(() => _opening = true);
    _awaitingReturn = true;
    try {
      await ModelTopUp.open(widget.config);
    } on Object catch (error) {
      _awaitingReturn = false;
      if (mounted)
        _notice(
          '无法打开服务商后台，请稍后再试：${errorMessage(error)}',
          kind: ToastKind.error,
        );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _notice(String text, {ToastKind kind = ToastKind.info}) =>
      ScaffoldMessenger.of(
        context,
      ).showToast(SnackBar(content: Text(text)), kind: kind);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final balance = _balance;
    final official = ModelBalanceClient.supports(widget.config);
    final canTopUp = widget.config.rechargeUrl.isNotEmpty;
    final colors = Theme.of(context).colorScheme;
    final connected = widget.config.usesAccountToken && balance is ModelBalance;
    final connect =
        widget.config.usesAccountToken &&
        !connected &&
        widget.config.isConfigured;
    final showDetails = official && balance is ModelBalance;
    const heading = Text('账户余额');
    final value = !showDetails
        ? Text(
            !official
                ? widget.config.rechargeUrl.isEmpty
                      ? '请在供应商网站查看余额'
                      : '${widget.config.displayName} 官方后台'
                : _loading
                ? '正在查询余额…'
                : connect
                ? '设置余额查询授权'
                : widget.config.isConfigured
                ? '查看账户余额'
                : '配置密钥后可查看账户余额',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, item) in balance.balances.indexed) ...[
                if (index > 0) const SizedBox(height: 8),
                BalanceAmount(item),
                if (item.toppedUp != null || item.granted != null) ...[
                  Text(
                    [
                      if (item.toppedUp != null) '充值余额 ${item.toppedUp}',
                      if (item.granted != null)
                        '${widget.config.balanceConfig!.grantedLabel} ${item.granted}',
                    ].join(' · '),
                  ),
                ],
              ],
              if (!balance.available) const Text('当前账户无余额可供调用'),
            ],
          );
    final tile = ListTile(
      minTileHeight: widget.overview ? null : settingsCardHeight,
      contentPadding: widget.overview
          ? const EdgeInsets.symmetric(horizontal: 8)
          : settingsCardPadding,
      shape: widget.overview
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(20)),
            )
          : null,
      onTap: connect
          ? (_loading ? null : _settings)
          : canTopUp && !_opening
          ? _topUp
          : null,
      titleTextStyle: widget.overview
          ? null
          : Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: showDetails ? null : 16,
              color: colors.onSurfaceVariant,
            ),
      title: widget.overview ? heading : value,
      subtitle: widget.overview ? value : null,
      trailing: _loading || _opening
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : canTopUp || connect
          ? const SettingsIcon(type: SettingsIconType.chevron)
          : null,
    );
    if (widget.overview) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: 15, color: colors.onSurfaceVariant),
            child: heading,
          ),
        ),
        Material(
          color: settingsFieldColor(context),
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: tile,
        ),
      ],
    );
  }
}
