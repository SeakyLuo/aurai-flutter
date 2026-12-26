import '../domain/model_provider.dart';
import 'openrouter_models.dart';
import 'request_adapter_runner.dart';

/// Offer only documented controls; leaving the preference at default sends no
/// extra parameter and preserves the provider's own behavior.
/// https://api-docs.deepseek.com/guides/thinking_mode/
/// https://developers.openai.com/api/docs/guides/reasoning
/// https://openrouter.ai/docs/guides/best-practices/reasoning-tokens
// https://help.aliyun.com/en/model-studio/deep-thinking
// https://platform.kimi.com/docs/guide/use-thinking-models
// https://docs.z.ai/guides/capabilities/thinking-mode
class ReasoningOptions {
  const ReasoningOptions(this.values);
  final List<ModelReasoning> values;
  String get title => values.contains(ModelReasoning.enabled) ? '思考模式' : '思考强度';
  ModelReasoning effective(ModelReasoning value) =>
      values.contains(value) ? value : ModelReasoning.automatic;

  static const _levels = [
    ModelReasoning.minimal,
    ModelReasoning.low,
    ModelReasoning.medium,
    ModelReasoning.high,
    ModelReasoning.xhigh,
    ModelReasoning.max,
  ];

  factory ReasoningOptions.forConfig(
    ModelConfig config, {
    bool providerDefault = false,
    String? apiName,
  }) {
    final model = apiName ?? config.apiModel;
    if (!providerDefault && model.isEmpty) return const ReasoningOptions([]);
    final service = config.service;
    if (service == ModelService.qwen ||
        service == ModelService.kimi ||
        service == ModelService.glm) {
      return const ReasoningOptions([
        ModelReasoning.enabled,
        ModelReasoning.none,
      ]);
    }
    if (service == ModelService.deepSeek) {
      return const ReasoningOptions([
        ModelReasoning.low,
        ModelReasoning.high,
        ModelReasoning.max,
      ]);
    }
    if (providerDefault) return const ReasoningOptions(_levels);
    if (service.usesOpenRouterCatalog) {
      final info = OpenRouterModels.lookup(config.baseUrl, model);
      if (info != null) {
        final reasoning = info.data['reasoning'] as Map?;
        if (reasoning != null) {
          if (!reasoning.containsKey('supported_efforts'))
            return const ReasoningOptions([]);
          final efforts = reasoning['supported_efforts'] as List?;
          if (efforts != null)
            return ReasoningOptions([
              for (final level in _levels)
                if (efforts.contains(level.name)) level,
            ]);
        } else if (!info.supports('reasoning')) {
          return const ReasoningOptions([]);
        }
      }
      return const ReasoningOptions(_levels);
    }
    final name = model.split('/').last;
    if (name.startsWith('gpt-6.3-astra')) {
      return ReasoningOptions([
        ModelReasoning.low,
        ModelReasoning.medium,
        ModelReasoning.high,
        ModelReasoning.xhigh,
        if (requestProtocol(config) == ProviderProtocol.responses)
          ModelReasoning.max,
      ]);
    }
    if (name.startsWith('gpt-4o') || name.startsWith('gpt-4.1'))
      return const ReasoningOptions([]);
    return const ReasoningOptions(_levels);
  }
}

Map<String, Object?> modelReasoningParameters(ModelConfig config) {
  final effort = config.reasoning;
  if (effort == ModelReasoning.automatic ||
      !ReasoningOptions.forConfig(config).values.contains(effort))
    return const {};
  if (effort == ModelReasoning.enabled || effort == ModelReasoning.none) {
    switch (config.service) {
      case ModelService.qwen:
        return {'enable_thinking': effort == ModelReasoning.enabled};
      case ModelService.kimi:
      case ModelService.glm:
        return {
          'thinking': {
            'type': effort == ModelReasoning.none ? 'disabled' : 'enabled',
          },
        };
    }
  }
  return {
    'reasoning': {'effort': effort.name},
  };
}
