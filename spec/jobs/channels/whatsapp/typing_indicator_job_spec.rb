require 'rails_helper'

RSpec.describe Channels::Whatsapp::TypingIndicatorJob do
  let(:whatsapp_channel) do
    create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let(:conversation) { create(:conversation, inbox: whatsapp_channel.inbox, account: whatsapp_channel.account) }
  let(:typing_url) { 'https://graph.facebook.com/v24.0/123456789/messages' }

  def create_message(message_type, source_id, created_at)
    create(:message, conversation: conversation, inbox: conversation.inbox, account: conversation.account,
                     message_type: message_type, source_id: source_id, created_at: created_at)
  end

  it 'enqueues on the high priority queue' do
    expect { described_class.perform_later(conversation) }
      .to have_enqueued_job(described_class).with(conversation).on_queue('high')
  end

  it 'shows typing for the latest incoming message from the customer' do
    create_message(:incoming, 'wamid.older', 3.minutes.ago)
    create_message(:incoming, 'wamid.latest', 2.minutes.ago)
    create_message(:outgoing, 'wamid.outgoing', 1.minute.ago)
    request = stub_request(:post, typing_url)
              .with(body: { messaging_product: 'whatsapp', status: 'read', message_id: 'wamid.latest',
                            typing_indicator: { type: 'text' } }.to_json)
              .to_return(status: 200, body: { success: true }.to_json, headers: { 'Content-Type' => 'application/json' })

    described_class.perform_now(conversation)

    expect(request).to have_been_requested.once
  end

  it 'does nothing when no incoming message has a source id' do
    create_message(:incoming, nil, 1.minute.ago)

    described_class.perform_now(conversation)

    expect(a_request(:post, typing_url)).not_to have_been_made
  end

  it 'does nothing for other providers' do
    dialog_channel = create(:channel_whatsapp, provider: 'default', sync_templates: false, validate_provider_config: false)
    dialog_conversation = create(:conversation, inbox: dialog_channel.inbox, account: dialog_channel.account)
    create(:message, conversation: dialog_conversation, inbox: dialog_conversation.inbox, account: dialog_conversation.account,
                     message_type: :incoming, source_id: 'wamid.dialog')

    described_class.perform_now(dialog_conversation)

    expect(a_request(:post, /messages/)).not_to have_been_made
  end

  it 'logs and moves on when the request fails' do
    create_message(:incoming, 'wamid.latest', 1.minute.ago)
    stub_request(:post, typing_url).to_raise(Net::OpenTimeout)
    allow(Rails.logger).to receive(:warn)

    expect { described_class.perform_now(conversation) }.not_to raise_error
    expect(Rails.logger).to have_received(:warn).with(/WHATSAPP_TYPING_INDICATOR/)
  end
end
