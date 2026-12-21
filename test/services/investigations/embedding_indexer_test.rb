require "test_helper"

class Investigations::EmbeddingIndexerTest < ActiveSupport::TestCase
  test "indexes embeddings into sqlite-vec and metadata table" do
    article = Article.create!(
      url: "https://example.com/indexer",
      normalized_url: "https://example.com/indexer",
      host: "example.com",
      title: "Rombo fiscal aumenta",
      body_text: "O texto discute Haddad, rombo fiscal e impostos.",
      fetch_status: :fetched
    )
    investigation = Investigation.create!(
      submitted_url: article.url,
      normalized_url: article.normalized_url,
      root_article: article,
      status: :completed
    )

    embedding_response = Struct.new(:vectors).new(Array.new(1536, 0.25))

    with_singleton_stub(SqliteVec, :ready?, true) do
      with_singleton_stub(SqliteVec, :insert!, true) do
        with_singleton_stub(RubyLLM, :embed, embedding_response) do
          record = Investigations::EmbeddingIndexer.call(investigation:)

          assert_predicate record, :indexed?
          assert_equal 1536, record.dimensions
          assert_equal "openai/text-embedding-3-small", record.model_id
          assert_equal 1536, JSON.parse(record.embedding_json).size
          assert_nil record.error_class
        end
      end
    end
  end

  test "records failures without raising" do
    article = Article.create!(
      url: "https://example.com/indexer-fail",
      normalized_url: "https://example.com/indexer-fail",
      host: "example.com",
      title: "Rombo fiscal aumenta",
      body_text: "O texto discute Haddad, rombo fiscal e impostos.",
      fetch_status: :fetched
    )
    investigation = Investigation.create!(
      submitted_url: article.url,
      normalized_url: article.normalized_url,
      root_article: article,
      status: :completed
    )

    with_singleton_stub(SqliteVec, :ready?, true) do
      with_singleton_stub(RubyLLM, :embed, ->(*) { raise StandardError, "provider down" }) do
        record = Investigations::EmbeddingIndexer.call(investigation:)

        assert_nil record
        persisted = investigation.reload.investigation_embedding
        assert_predicate persisted, :failed?
        assert_equal "StandardError", persisted.error_class
        assert_match "provider down", persisted.error_message
      end
    end
  end

  test "sends hopscotch embeddings to the hopscotch api with the hopscotch key" do
    config = Rails.configuration.x.frank_investigator
    originals = [ config.embedding_provider, config.embedding_model, config.embedding_dimensions ]
    original_hopscotch = ENV["HOPSCOTCH_API_KEY"]
    config.embedding_provider = "hopscotch"
    config.embedding_model = "cohere/embed-multilingual-v3.0"
    config.embedding_dimensions = 1024
    ENV["HOPSCOTCH_API_KEY"] = "test-hopscotch-key"

    article = Article.create!(
      url: "https://example.com/indexer-hopscotch",
      normalized_url: "https://example.com/indexer-hopscotch",
      host: "example.com",
      title: "Rombo fiscal aumenta",
      body_text: "O texto discute Haddad, rombo fiscal e impostos.",
      fetch_status: :fetched
    )
    investigation = Investigation.create!(
      submitted_url: article.url,
      normalized_url: article.normalized_url,
      root_article: article,
      status: :completed
    )

    request_stub = stub_request(:post, "https://api.hopscotchlabs.ai/v1/embeddings")
      .with(headers: { "Authorization" => "Bearer test-hopscotch-key" }) do |request|
        payload = JSON.parse(request.body)
        assert_equal "cohere/embed-multilingual-v3.0", payload.fetch("model")
        assert_equal 1024, payload.fetch("dimensions")
        true
      end
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          object: "list",
          model: "cohere/embed-multilingual-v3.0",
          data: [ { object: "embedding", index: 0, embedding: Array.new(1024, 0.25) } ],
          usage: { prompt_tokens: 12, total_tokens: 12 }
        }.to_json
      )

    with_singleton_stub(SqliteVec, :ready?, true) do
      with_singleton_stub(SqliteVec, :insert!, true) do
        record = Investigations::EmbeddingIndexer.call(investigation:)

        assert_predicate record, :indexed?
        assert_equal 1024, record.dimensions
        assert_equal "cohere/embed-multilingual-v3.0", record.model_id
      end
    end
    assert_requested request_stub, times: 1
  ensure
    config.embedding_provider, config.embedding_model, config.embedding_dimensions = originals
    ENV["HOPSCOTCH_API_KEY"] = original_hopscotch
  end

  private

  def with_singleton_stub(receiver, method_name, value)
    original_method = receiver.method(method_name) if receiver.respond_to?(method_name)

    receiver.define_singleton_method(method_name) do |*args|
      value.respond_to?(:call) ? value.call(*args) : value
    end
    yield
  ensure
    if original_method
      receiver.define_singleton_method(method_name, original_method)
    else
      receiver.singleton_class.remove_method(method_name)
    end
  end
end
