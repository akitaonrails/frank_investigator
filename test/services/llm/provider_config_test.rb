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
      "openrouter" => "openai/gpt-5-mini",
      "cheaperinference" => "gpt-5.4-mini",
      "hopscotch" => "z-ai/glm-5.3",
      "martllm" => "x-ai/grok-4.3"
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

  test "uses cheaper inference key and api base when llm provider is cheaperinference" do
    original_provider = Rails.configuration.x.frank_investigator.llm_provider
    original_models = Rails.configuration.x.frank_investigator.llm_models
    original_cheaper_inference = ENV["CHEAPER_INFERENCE_API_KEY"]
    original_openrouter = ENV["OPENROUTER_API_KEY"]

    Rails.configuration.x.frank_investigator.llm_provider = "cheaperinference"
    Rails.configuration.x.frank_investigator.llm_models = [ "gpt-5.4-mini" ]
    ENV["CHEAPER_INFERENCE_API_KEY"] = "test-cheaper-inference-key"
    ENV.delete("OPENROUTER_API_KEY")

    assert_equal "CHEAPER_INFERENCE_API_KEY", Llm::ProviderConfig.api_key_env
    assert_equal "gpt-5.4-mini", Llm::ProviderConfig.default_models_for("cheaperinference")
    assert_predicate Llm::ProviderConfig, :available?

    chat = Llm::ProviderConfig.chat(model: "gpt-5.4-mini")
    assert_equal "gpt-5.4-mini", chat.model.id
    assert_equal "https://api.cheaperinference.com/v1", chat.provider.api_base
    assert_equal "Bearer test-cheaper-inference-key", chat.provider.headers["Authorization"]
    assert_nil RubyLLM.config.openai_api_base
  ensure
    Rails.configuration.x.frank_investigator.llm_provider = original_provider
    Rails.configuration.x.frank_investigator.llm_models = original_models
    ENV["CHEAPER_INFERENCE_API_KEY"] = original_cheaper_inference
    ENV["OPENROUTER_API_KEY"] = original_openrouter
  end

  test "uses hopscotch key and api base when llm provider is hopscotch" do
    original_provider = Rails.configuration.x.frank_investigator.llm_provider
    original_models = Rails.configuration.x.frank_investigator.llm_models
    original_hopscotch = ENV["HOPSCOTCH_API_KEY"]
    original_openrouter = ENV["OPENROUTER_API_KEY"]

    Rails.configuration.x.frank_investigator.llm_provider = "hopscotch"
    Rails.configuration.x.frank_investigator.llm_models = [ "z-ai/glm-5.3" ]
    ENV["HOPSCOTCH_API_KEY"] = "test-hopscotch-key"
    ENV.delete("OPENROUTER_API_KEY")

    assert_equal "HOPSCOTCH_API_KEY", Llm::ProviderConfig.api_key_env
    assert_equal "z-ai/glm-5.3", Llm::ProviderConfig.default_models_for("hopscotch")
    assert_predicate Llm::ProviderConfig, :available?

    chat = Llm::ProviderConfig.chat(model: "z-ai/glm-5.3")
    assert_equal "z-ai/glm-5.3", chat.model.id
    assert_equal "https://api.hopscotchlabs.ai/v1", chat.provider.api_base
    assert_equal "Bearer test-hopscotch-key", chat.provider.headers["Authorization"]
    assert_nil RubyLLM.config.openai_api_base

    claim = Claim.create!(canonical_text: "The report confirms the claim", canonical_fingerprint: "hopscotch_provider")
    verdict = { verdict: "supported", confidence_score: 0.85, reason_summary: "The report supports the claim." }
    request_stub = stub_request(:post, "https://api.hopscotchlabs.ai/v1/chat/completions")
      .with(headers: { "Authorization" => "Bearer test-hopscotch-key" }) do |request|
        payload = JSON.parse(request.body)
        assert_equal "z-ai/glm-5.3", payload.fetch("model")
        assert_equal "json_schema", payload.dig("response_format", "type")
        assert_equal "claim_assessment", payload.dig("response_format", "json_schema", "name")
        assert_equal true, payload.dig("response_format", "json_schema", "strict")
        true
      end
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          id: "chatcmpl-hopscotch-test",
          model: "z-ai/glm-5.3",
          choices: [ { message: { role: "assistant", content: verdict.to_json }, finish_reason: "stop" } ],
          usage: { prompt_tokens: 100, completion_tokens: 50, total_tokens: 150 }
        }.to_json
      )

    result = Llm::RubyLlmClient.new.call(claim:, evidence_packet: [])
    assert_not_nil result
    assert_equal "supported", result.verdict
    assert_requested request_stub, times: 1
  ensure
    Rails.configuration.x.frank_investigator.llm_provider = original_provider
    Rails.configuration.x.frank_investigator.llm_models = original_models
    ENV["HOPSCOTCH_API_KEY"] = original_hopscotch
    ENV["OPENROUTER_API_KEY"] = original_openrouter
  end

  test "uses martllm key and api base when llm provider is martllm" do
    original_provider = Rails.configuration.x.frank_investigator.llm_provider
    original_models = Rails.configuration.x.frank_investigator.llm_models
    original_martllm = ENV["MARTLLM_API_KEY"]
    original_openai = ENV["OPENAI_API_KEY"]

    Rails.configuration.x.frank_investigator.llm_provider = "martllm"
    Rails.configuration.x.frank_investigator.llm_models = [ "x-ai/grok-4.3" ]
    ENV["MARTLLM_API_KEY"] = "test-martllm-key"
    ENV.delete("OPENAI_API_KEY")

    assert_equal "MARTLLM_API_KEY", Llm::ProviderConfig.api_key_env
    assert_equal "x-ai/grok-4.3", Llm::ProviderConfig.primary_model
    assert_predicate Llm::ProviderConfig, :available?

    chat = Llm::ProviderConfig.chat(model: "x-ai/grok-4.3")
    assert_equal "https://api.martllm.com/v1", chat.provider.api_base
    assert_equal "Bearer test-martllm-key", chat.provider.headers["Authorization"]
    assert_nil RubyLLM.config.openai_api_base

    claim = Claim.create!(canonical_text: "The ministry published the figure", canonical_fingerprint: "martllm_provider")
    stub = stub_request(:post, "https://api.martllm.com/v1/chat/completions")
      .with(headers: { "Authorization" => "Bearer test-martllm-key" }) do |request|
        body = JSON.parse(request.body)
        body.fetch("model") == "x-ai/grok-4.3" && body.dig("response_format", "json_schema", "strict") == true
      end
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          id: "chatcmpl-martllm-test",
          model: "x-ai/grok-4.3",
          choices: [ {
            message: { role: "assistant", content: { verdict: "disputed", confidence_score: 0.6, reason_summary: "Sources disagree." }.to_json },
            finish_reason: "stop"
          } ],
          usage: { prompt_tokens: 80, completion_tokens: 40, total_tokens: 120 }
        }.to_json
      )

    assessment = Llm::RubyLlmClient.new.call(claim:, evidence_packet: [])
    assert_equal "disputed", assessment&.verdict
    assert_requested stub, times: 1

    ENV.delete("MARTLLM_API_KEY")
    assert_not Llm::ProviderConfig.available?
  ensure
    Rails.configuration.x.frank_investigator.llm_provider = original_provider
    Rails.configuration.x.frank_investigator.llm_models = original_models
    ENV["MARTLLM_API_KEY"] = original_martllm
    ENV["OPENAI_API_KEY"] = original_openai
  end
end
