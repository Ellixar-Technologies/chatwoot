require 'rails_helper'

describe Whatsapp::AppWebhookSubscriptionService do
  let(:access_token) { 'test_access_token' }
  let(:app_secret) { 'manual_app_secret' }
  let(:api_version) { 'v22.0' }
  let(:service) { described_class.new(access_token, app_secret) }
  let(:callback_url) { 'https://example.com/webhooks/whatsapp/+15550001111' }
  let(:verify_token) { 'test_verify_token' }
  let(:subscriptions_url) { "https://graph.facebook.com/#{api_version}/meta_app_id/subscriptions" }

  before do
    allow(GlobalConfigService).to receive(:load).with('WHATSAPP_API_VERSION', 'v22.0').and_return(api_version)
    stub_request(:get, "https://graph.facebook.com/#{api_version}/app")
      .with(headers: { 'Authorization' => "Bearer #{access_token}" })
      .to_return(status: 200, body: { id: 'meta_app_id', name: 'Test app' }.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  def stub_subscriptions(data)
    stub_request(:get, subscriptions_url)
      .with(query: { access_token: "meta_app_id|#{app_secret}" })
      .to_return(status: 200, body: { data: data }.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  context 'when the app has no WhatsApp webhook yet' do
    before { stub_subscriptions([{ object: 'page', callback_url: 'https://other.example/hook', active: true, fields: [] }]) }

    it 'creates the app webhook with the callback, verify token and default fields' do
      create_stub = stub_request(:post, subscriptions_url)
                    .with(body: {
                            object: 'whatsapp_business_account',
                            callback_url: callback_url,
                            verify_token: verify_token,
                            fields: 'messages,smb_message_echoes',
                            access_token: "meta_app_id|#{app_secret}"
                          })
                    .to_return(status: 200, body: { success: true }.to_json, headers: { 'Content-Type' => 'application/json' })

      service.ensure_subscribed(callback_url, verify_token)
      expect(create_stub).to have_been_requested
    end

    it 'raises when Meta refuses the new webhook' do
      stub_request(:post, subscriptions_url).to_return(status: 400, body: { error: { message: 'bad verify token' } }.to_json)
      expect { service.ensure_subscribed(callback_url, verify_token) }.to raise_error(/App webhook subscription failed/)
    end
  end

  context 'when the app webhook already receives messages' do
    before do
      stub_subscriptions([{ object: 'whatsapp_business_account', callback_url: 'https://elsewhere.example/hook', active: true,
                            fields: [{ name: 'messages' }] }])
    end

    it 'leaves it alone' do
      service.ensure_subscribed(callback_url, verify_token)
      expect(a_request(:post, subscriptions_url)).not_to have_been_made
    end
  end

  context 'when the app webhook exists but does not receive messages' do
    before do
      stub_subscriptions([{ object: 'whatsapp_business_account', callback_url: 'https://elsewhere.example/hook', active: true,
                            fields: [{ name: 'account_update' }] }])
    end

    it 'raises a clear error and does not replace it' do
      expect { service.ensure_subscribed(callback_url, verify_token) }
        .to raise_error(%r{already has a WhatsApp webhook \(https://elsewhere.example/hook\)})
      expect(a_request(:post, subscriptions_url)).not_to have_been_made
    end
  end
end
