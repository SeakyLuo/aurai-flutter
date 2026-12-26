import '../domain/model_provider.dart';
import '../domain/tool_models.dart';
import '../providers/model_balance.dart';

class GetModelBalanceTool implements AgentTool, RuntimeCapabilityAgentTool {
  GetModelBalanceTool(this.settings);
  final ModelSettings settings;
  final _client = ModelBalanceClient();

  @override
  ToolDefinition get definition => ToolDefinition(
    name: 'getModelBalance',
    description:
        'Query the selected provider using its saved credentials. Use provider references from listModelProviders. If authorizationRequired is true, direct the user to connect their account in provider settings. Never request credentials in chat. For monetary balances the total includes grants. Preserve currencies and query fresh when asked.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'provider': {
          'type': 'string',
          'enum': [
            'current',
            for (final service in settings.profiles.keys) service.name,
          ],
          'description':
              'current uses the active provider; select a provider to query its saved account even when another model is active.',
        },
      },
      'required': ['provider'],
      'additionalProperties': false,
    },
    safety: ToolSafety.readOnly,
    capabilityId: 'model.balance',
    executionTimeout: Duration(seconds: 12),
  );

  @override
  Future<ToolResult> execute(ToolCall call) async {
    final provider = call.arguments['provider'] as String;
    final service = provider == 'current'
        ? settings.activeService
        : settings.profiles.keys.firstWhere((s) => s.name == provider);
    try {
      final balance = await _client.load(settings.profile(service));
      return ToolResult(
        callId: call.id,
        toolName: call.name,
        status: ToolResultStatus.success,
        output: balance.toJson(),
      );
    } on ModelProviderException catch (error) {
      return ToolResult(
        callId: call.id,
        toolName: call.name,
        status: ToolResultStatus.error,
        output: {'provider': service.label, 'error': error.toString()},
      );
    }
  }

  @override
  Future<void> cancel() async => _client.close();
}
