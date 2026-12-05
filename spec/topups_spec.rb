# frozen_string_literal: true

RSpec.describe "top-ups" do
  let(:id) { "pay_01KD7Q2M8XN4T6R9V3B5C7E1FH" }
  let(:topup) do
    {
      "id" => id, "object" => "topup", "status" => "created", "amount" => 500_000, "currency" => "TZS",
      "fee" => nil, "net" => nil, "phone" => "+255712345000", "prompt" => false, "checkout" => nil,
      "reference" => "FLOAT-DEC-03", "description" => "Balance top-up", "failure" => nil, "livemode" => false,
      "expires_at" => "2026-12-03T10:30:00.000Z", "succeeded_at" => nil,
      "created_at" => "2026-12-03T10:00:00.000Z", "updated_at" => "2026-12-03T10:00:00.000Z"
    }
  end
  let(:body) { { amount: 500_000, phone: "+255712345000", prompt: false, reference: "FLOAT-DEC-03" } }

  def list(items, has_more, cursor)
    { "object" => "list", "data" => items, "has_more" => has_more, "next_cursor" => cursor }
  end

  it "creates with the documented request and the idempotency key" do
    h = Support::Harness.new.enqueue_json(202, topup)
    result = h.client.topups.create(body, idempotency_key: "topup-1")
    req = h.requests.first
    expect(req.method.to_s.upcase).to eq("POST")
    expect(req.uri.path).to eq("/v1/topups")
    expect(Support.header(req, "Idempotency-Key")).to eq("topup-1")
    expect(JSON.parse(req.body)).to eq(JSON.parse(JSON.generate(body)))
    expect(result).to be_a(PaySafe::Topup)
    expect(result.id).to eq(id)
    expect(result.checkout).to be_nil
    expect(result.fee).to be_nil
  end

  it "generates an idempotency key and omits prompt when not given" do
    h = Support::Harness.new.enqueue_json(202, topup)
    h.client.topups.create(amount: 5000, phone: "+255712345000")
    expect(Support.header(h.requests.first, "Idempotency-Key")).not_to be_nil
    expect(JSON.parse(h.requests.first.body)).not_to have_key("prompt")
  end

  [
    { amount: 999 }, { amount: 10_000_001 }, { phone: "0712345000" }, { prompt: "yes" }, { currency: "USD" },
    { reference: "x" * 121 }, { description: "x" * 256 }, { expires_in: 59 }, { expires_in: 86_401 }
  ].each do |override|
    it "rejects #{override.inspect} before sending" do
      h = Support::Harness.new
      expect { h.client.topups.create({ amount: 500_000, phone: "+255712345000" }.merge(override)) }
        .to raise_error(PaySafe::InvalidRequestError)
      expect(h.request_count).to eq(0)
    end
  end

  it "requires a phone" do
    h = Support::Harness.new
    expect { h.client.topups.create(amount: 5000) }.to raise_error(PaySafe::InvalidRequestError)
  end

  it "gets one top-up and exposes checkout" do
    checkout = { "pay_token" => "80008000", "qr" => "000201010212", "url" => nil }
    h = Support::Harness.new.enqueue_json(200, topup.merge("status" => "requires_action", "checkout" => checkout))
    result = h.client.topups.get(id)
    req = h.requests.first
    expect(req.method.to_s.upcase).to eq("GET")
    expect(req.uri.path).to eq("/v1/topups/#{id}")
    expect(Support.header(req, "Idempotency-Key")).to be_nil
    expect(result.checkout).to eq(checkout)
    expect(result.terminal?).to be(false)
  end

  it "rejects a malformed id" do
    h = Support::Harness.new
    expect { h.client.topups.get("../payments") }.to raise_error(PaySafe::InvalidRequestError)
    expect(h.request_count).to eq(0)
  end

  it "lists and auto-pages with the same limit" do
    h = Support::Harness.new
                        .enqueue_json(200, list([topup.merge("id" => "pay_1")], true, "c2"))
                        .enqueue_json(200, list([topup.merge("id" => "pay_2")], false, nil))
    page = h.client.topups.list(limit: 1)
    expect(page.auto_paging_each.map(&:id)).to eq(%w[pay_1 pay_2])
    expect(h.requests[0].uri.path).to eq("/v1/topups")
    expect(h.requests[1].uri.query_values).to eq("limit" => "1", "cursor" => "c2")
  end
end
