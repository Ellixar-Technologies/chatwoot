require 'rails_helper'

describe Conversations::TypingStatusManager do
  let(:whatsapp_channel) do
    create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let(:conversation) { create(:conversation, inbox: whatsapp_channel.inbox, account: whatsapp_channel.account) }
  let(:agent_bot) { create(:agent_bot, account: conversation.account) }
  let(:throttle_key) { format(Redis::RedisKeys::WHATSAPP_TYPING_INDICATOR, conversation_id: conversation.id) }

  def toggle(target, typing_status, is_private: false)
    described_class.new(target, agent_bot, { typing_status: typing_status, is_private: is_private }).toggle_typing_status
  end

  before do
    allow(Rails.configuration.dispatcher).to receive(:dispatch)
    Redis::Alfred.delete(throttle_key)
  end

  after { Redis::Alfred.delete(throttle_key) }

  it 'shows the WhatsApp typing indicator when typing turns on' do
    expect { toggle(conversation, 'on') }
      .to have_enqueued_job(Channels::Whatsapp::TypingIndicatorJob).with(conversation)
  end

  it 'sends the typing indicator at most once every 20 seconds per conversation' do
    toggle(conversation, 'on')

    expect { toggle(conversation, 'on') }.not_to have_enqueued_job(Channels::Whatsapp::TypingIndicatorJob)
    expect(Redis::Alfred.ttl(throttle_key)).to be_between(1, 20)
  end

  it 'sends it again once the throttle window has passed' do
    toggle(conversation, 'on')
    Redis::Alfred.delete(throttle_key)

    expect { toggle(conversation, 'on') }.to have_enqueued_job(Channels::Whatsapp::TypingIndicatorJob)
  end

  it 'does nothing when typing turns off' do
    expect { toggle(conversation, 'off') }.not_to have_enqueued_job(Channels::Whatsapp::TypingIndicatorJob)
  end

  it 'does nothing while a private note is being written' do
    expect { toggle(conversation, 'on', is_private: 'true') }.not_to have_enqueued_job(Channels::Whatsapp::TypingIndicatorJob)
  end

  it 'does nothing for other WhatsApp providers' do
    dialog_channel = create(:channel_whatsapp, provider: 'default', sync_templates: false, validate_provider_config: false)
    dialog_conversation = create(:conversation, inbox: dialog_channel.inbox, account: dialog_channel.account)

    expect { toggle(dialog_conversation, 'on') }.not_to have_enqueued_job(Channels::Whatsapp::TypingIndicatorJob)
  end

  it 'does nothing for other channels' do
    web_conversation = create(:conversation, account: conversation.account)

    expect { toggle(web_conversation, 'on') }.not_to have_enqueued_job(Channels::Whatsapp::TypingIndicatorJob)
  end

  it 'still dispatches the dashboard typing event' do
    toggle(conversation, 'on')

    expect(Rails.configuration.dispatcher).to have_received(:dispatch)
      .with(Conversation::CONVERSATION_TYPING_ON, kind_of(Time), { conversation: conversation, user: agent_bot, is_private: false })
  end
end
