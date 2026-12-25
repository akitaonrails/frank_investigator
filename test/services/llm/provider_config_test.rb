require "test_helper"

class Llm::ProviderConfigTest < ActiveSupport::TestCase
  test "uses openai api key when llm provider is openai" do
    original_provider = Rails.configuration.x.frank_investigator.llm_provider
    original_models = Rails.configuration.x.frank_investigator.llm_models
    original_openai = ENV["OPENAI_API_KEY"]
    original_openrouter = ENV["OPENROUTER_API_KEY"]

    Rails.configuration.x.frank_investigator.llm_provider = "openai"
    Rails.configuration.x.frank_investigator.llm_models = [ "gpt-5-mini" ]
    ENV["OPENAI_API_KEY"] = "test-openai-key"
    ENV.delete("OPENROUTER_API_KEY")

    assert_equal "OPENAI_API_KEY", Llm::ProviderConfig.api_key_env
    assert_predicate Llm::ProviderConfig, :available?
    assert_equal :openai, Llm::ProviderConfig.provider_symbol
  ensure
    Rails.configuration.x.frank_investigator.llm_provider = original_provider
    Rails.configuration.x.frank_investigator.llm_models = original_models
    ENV["OPENAI_API_KEY"] = original_openai
    ENV["OPENROUTER_API_KEY"] = original_openrouter
  end

  test "analyzer model fallbacks use the selected provider and preserve explicit models" do
    original_provider = Rails.configuration.x.frank_investigator.llm_provider
    original_models = Rails.configuration.x.frank_investigator.llm_models
    analyzer = Class.new { include Analyzers::LlmHelpers }.new

    expected_fallbacks = {
      "openai" => "gpt-6.1-terra",
      "openrouter" => "openai/gpt-5-mini"
    }

    expected_fallbacks.each do |provider, expected|
      Rails.configuration.x.frank_investigator.llm_provider = provider
      Rails.configuration.x.frank_investigator.llm_models = [ nil, "" ]

      assert_equal expected, analyzer.send(:primary_model)
      assert_equal expected, Analyzers::EvidenceRelationshipAnalyzer.contradiction_model_class
      assert_not Llm::ProviderConfig.available?

      Rails.configuration.x.frank_investigator.llm_models = [ "", "custom-model", "another-model" ]
      assert_equal "custom-model", analyzer.send(:primary_model)
      assert_equal "custom-model", Analyzers::EvidenceRelationshipAnalyzer.contradiction_model_class
    end
  ensure
    Rails.configuration.x.frank_investigator.llm_provider = original_provider
    Rails.configuration.x.frank_investigator.llm_models = original_models
  end

  test "unrecognized providers fall back to openrouter" do
    original_provider = Rails.configuration.x.frank_investigator.llm_provider

    %w[unknown_vendor custom_gateway].each do |vendor|
      Rails.configuration.x.frank_investigator.llm_provider = vendor

      assert_equal "openrouter", Llm::ProviderConfig.provider
      assert_equal "OPENROUTER_API_KEY", Llm::ProviderConfig.api_key_env
      assert_equal Llm::ProviderConfig::OPENROUTER_DEFAULT_MODELS, Llm::ProviderConfig.default_models_for(vendor)
    end
  ensure
    Rails.configuration.x.frank_investigator.llm_provider = original_provider
  end
end
