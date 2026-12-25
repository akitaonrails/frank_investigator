module Llm
  module ProviderConfig
    extend self

    OPENROUTER_DEFAULT_MODELS = "openai/gpt-5-mini,anthropic/claude-sonnet-4-6,google/gemini-2.5-pro".freeze
    OPENAI_DEFAULT_MODELS = "gpt-6.1-terra".freeze
    CHEAPER_INFERENCE_DEFAULT_MODELS = "gpt-5.4-mini".freeze
    CHEAPER_INFERENCE_API_BASE = "https://api.cheaperinference.com/v1".freeze
    HOPSCOTCH_DEFAULT_MODELS = "z-ai/glm-5.3".freeze
    HOPSCOTCH_API_BASE = "https://api.hopscotchlabs.ai/v1".freeze
    TRUSTEDROUTER_DEFAULT_MODELS = "deepseek/deepseek-v4-flash".freeze
    TRUSTEDROUTER_API_BASE = "https://api.trustedrouter.com/v1".freeze
    KNOWN_PROVIDERS = %w[openrouter openai cheaperinference hopscotch trustedrouter].freeze

    def provider
      raw = Rails.configuration.x.frank_investigator.llm_provider.to_s.presence || "openrouter"
      unless KNOWN_PROVIDERS.include?(raw)
        Rails.logger.warn("[ProviderConfig] Unrecognized LLM provider #{raw.inspect}, falling back to openrouter")
        return "openrouter"
      end
      raw
    end

    def models
      Array(Rails.configuration.x.frank_investigator.llm_models).reject(&:blank?)
    end

    def primary_model
      models.first || default_models_for(provider).split(",").first
    end

    def available?
      defined?(RubyLLM) && api_key_present? && models.any?
    end

    def api_key_present?
      ENV[api_key_env].present?
    end

    def api_key_env
      case provider
      when "openai"
        "OPENAI_API_KEY"
      when "cheaperinference"
        "CHEAPER_INFERENCE_API_KEY"
      when "hopscotch"
        "HOPSCOTCH_API_KEY"
      when "trustedrouter"
        "TRUSTEDROUTER_API_KEY"
      else
        "OPENROUTER_API_KEY"
      end
    end

    def default_models_for(selected_provider)
      case selected_provider.to_s
      when "openai"
        OPENAI_DEFAULT_MODELS
      when "cheaperinference"
        CHEAPER_INFERENCE_DEFAULT_MODELS
      when "hopscotch"
        HOPSCOTCH_DEFAULT_MODELS
      when "trustedrouter"
        TRUSTEDROUTER_DEFAULT_MODELS
      else
        OPENROUTER_DEFAULT_MODELS
      end
    end

    def provider_symbol
      provider.to_sym
    end

    def assume_model_exists?
      provider.present?
    end

    def chat(model:)
      return cheaper_inference_chat(model:) if provider == "cheaperinference"
      return hopscotch_chat(model:) if provider == "hopscotch"
      return trusted_router_chat(model:) if provider == "trustedrouter"

      RubyLLM.chat(
        model:,
        provider: provider_symbol,
        assume_model_exists: assume_model_exists?
      )
    end

    private

    # Cheaper Inference is OpenAI-compatible. RubyLLM has no native provider
    # for it, so use the OpenAI provider in an isolated context with its own
    # key and API base. The global OpenAI configuration stays untouched.
    def cheaper_inference_chat(model:)
      RubyLLM.context do |config|
        config.openai_api_key = ENV["CHEAPER_INFERENCE_API_KEY"]
        config.openai_api_base = CHEAPER_INFERENCE_API_BASE
      end.chat(model:, provider: :openai, assume_model_exists: true)
    end

    # Hopscotch is OpenAI-compatible and takes pinned provider/model ids such
    # as z-ai/glm-5.3. Same isolated OpenAI context as Cheaper Inference.
    def hopscotch_chat(model:)
      RubyLLM.context do |config|
        config.openai_api_key = ENV["HOPSCOTCH_API_KEY"]
        config.openai_api_base = HOPSCOTCH_API_BASE
      end.chat(model:, provider: :openai, assume_model_exists: true)
    end

    # TrustedRouter is OpenAI-compatible and takes vendor/model ids such as
    # deepseek/deepseek-v4-flash. Same isolated OpenAI context as above, plus
    # an X-Title header that names the app.
    def trusted_router_chat(model:)
      RubyLLM.context do |config|
        config.openai_api_key = ENV["TRUSTEDROUTER_API_KEY"]
        config.openai_api_base = TRUSTEDROUTER_API_BASE
      end.chat(model:, provider: :openai, assume_model_exists: true)
        .with_headers("X-Title" => "Frank Investigator")
    end
  end
end
