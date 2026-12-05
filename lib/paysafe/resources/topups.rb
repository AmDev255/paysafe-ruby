# frozen_string_literal: true

module PaySafe
  module Resources
    class Topups < Base
      MIN_AMOUNT = 1000
      MAX_AMOUNT = 10_000_000

      # Opens a top-up into your own balance (202 Accepted). An Idempotency-Key is generated when opts has none.
      # checkout is nil in the first response; call get a moment later to read it.
      def create(params, opts = {})
        p = Util.stringify(params)
        Validate.amount(p["amount"], MIN_AMOUNT, MAX_AMOUNT, "amount")
        Validate.phone(p["phone"], "phone")
        raise InvalidRequestError.new("prompt must be a boolean", "prompt") unless p["prompt"].nil? || [true, false].include?(p["prompt"])

        Validate.enum(p["currency"], "currency", %w[TZS])
        Validate.string(p["reference"], "reference", 1, 120)
        Validate.string(p["description"], "description", 1, 255)
        Validate.optional_amount(p["expires_in"], 60, 86_400, "expires_in")
        decode(send("POST", path("topups"), body: encode(p), opts: RequestOptions.with_key(opts)), Topup)
      end

      def list(params = {}, opts = {})
        p = Util.stringify(params)
        Page.from_response(send("GET", path("topups"), query: query(p), opts: opts), Topup) { |cursor| list(p.merge("cursor" => cursor), opts) }
      end

      # The id is the id of the underlying payment (pay_...).
      def get(id, opts = {})
        decode(send("GET", path("topups", Validate.id(id)), opts: opts), Topup)
      end
    end
  end
end
