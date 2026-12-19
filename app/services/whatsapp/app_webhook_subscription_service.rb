# Meta refuses a phone-level callback override until the app itself has a WhatsApp Business Account
# webhook subscribed to `messages`. Manual setup has no other step that creates it, so this adds one
# when the app has none. An existing app webhook is never replaced: its callback may belong to another system.
class Whatsapp::AppWebhookSubscriptionService
  BASE_URI = Whatsapp::FacebookApiClient::BASE_URI
  FIELDS = Whatsapp::FacebookApiClient::WEBHOOK_DEFAULT_FIELDS

  def initialize(access_token, app_secret)
    @access_token = access_token
    @app_secret = app_secret
    @api_version = GlobalConfigService.load('WHATSAPP_API_VERSION', 'v22.0')
  end

  def ensure_subscribed(callback_url, verify_token)
    existing = subscriptions.find { |sub| sub['object'] == 'whatsapp_business_account' }
    return existing if receives_messages?(existing)
    raise conflict_message(existing) if existing.present?

    response = HTTParty.post(
      "#{BASE_URI}/#{@api_version}/#{app_id}/subscriptions",
      body: {
        object: 'whatsapp_business_account',
        callback_url: callback_url,
        verify_token: verify_token,
        fields: FIELDS.join(','),
        access_token: app_token
      }
    )
    handle_response(response, 'App webhook subscription failed')
  end

  private

  def app_id
    @app_id ||= begin
      response = HTTParty.get("#{BASE_URI}/#{@api_version}/app", headers: { 'Authorization' => "Bearer #{@access_token}" })
      handle_response(response, 'App lookup for access token failed')['id']
    end
  end

  def app_token
    "#{app_id}|#{@app_secret}"
  end

  def subscriptions
    response = HTTParty.get("#{BASE_URI}/#{@api_version}/#{app_id}/subscriptions", query: { access_token: app_token })
    handle_response(response, 'App webhook subscriptions fetch failed').fetch('data', [])
  end

  def receives_messages?(subscription)
    return false if subscription.blank? || !subscription['active']

    subscription.fetch('fields', []).any? { |field| field['name'] == 'messages' }
  end

  def conflict_message(subscription)
    "The Meta app already has a WhatsApp webhook (#{subscription['callback_url']}) that is inactive or not " \
      'subscribed to messages. Fix it under WhatsApp > Configuration in the Meta app dashboard, then retry.'
  end

  def handle_response(response, error_message)
    raise "#{error_message}: #{response.body}" unless response.success?

    response.parsed_response
  end
end
