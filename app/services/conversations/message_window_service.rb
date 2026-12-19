class Conversations::MessageWindowService
  MESSAGING_WINDOW_24_HOURS = 24.hours
  MESSAGING_WINDOW_7_DAYS = 7.days

  def initialize(conversation)
    @conversation = conversation
  end

  def can_reply?
    return true if messaging_window.blank?

    last_message_in_messaging_window?(messaging_window) || last_call_in_messaging_window?(messaging_window)
  end

  private

  def messaging_window
    case @conversation.inbox.channel_type
    when 'Channel::Api'
      api_messaging_window
    when 'Channel::FacebookPage'
      messenger_messaging_window
    when 'Channel::Instagram'
      instagram_messaging_window
    when 'Channel::Tiktok'
      tiktok_messaging_window
    when 'Channel::Whatsapp'
      MESSAGING_WINDOW_24_HOURS
    when 'Channel::TwilioSms'
      twilio_messaging_window
    end
  end

  def last_message_in_messaging_window?(time)
    return false if last_incoming_message.nil?

    Time.current < last_incoming_message.created_at + time
  end

  # A WhatsApp call from the customer also opens the window. Calls do not reach the inbox, so the
  # service that answers them stamps the conversation with custom attribute last_call_at (Unix time).
  def last_call_in_messaging_window?(time)
    return false unless @conversation.inbox.channel_type == 'Channel::Whatsapp'

    called_at = @conversation.custom_attributes&.dig('last_call_at').to_i
    called_at.positive? && Time.current < Time.zone.at(called_at) + time
  end

  def api_messaging_window
    return if @conversation.inbox.channel.additional_attributes['agent_reply_time_window'].blank?

    @conversation.inbox.channel.additional_attributes['agent_reply_time_window'].to_i.hours
  end

  # Check medium of the inbox to determine the messaging window
  def twilio_messaging_window
    @conversation.inbox.channel.medium == 'whatsapp' ? MESSAGING_WINDOW_24_HOURS : nil
  end

  def messenger_messaging_window
    meta_messaging_window('ENABLE_MESSENGER_CHANNEL_HUMAN_AGENT')
  end

  def instagram_messaging_window
    meta_messaging_window('ENABLE_INSTAGRAM_CHANNEL_HUMAN_AGENT')
  end

  def tiktok_messaging_window
    48.hours
  end

  def meta_messaging_window(config_key)
    GlobalConfigService.load(config_key, nil) ? MESSAGING_WINDOW_7_DAYS : MESSAGING_WINDOW_24_HOURS
  end

  def last_incoming_message
    @last_incoming_message ||= incoming_messages.last
  end

  # WhatsApp's window belongs to the customer's number, not to one conversation, so count their
  # messages in every conversation of this inbox.
  def incoming_messages
    scope = Message.where(account_id: @conversation.account_id).incoming
    return scope.where(conversation_id: @conversation.id) unless whatsapp_contact_window?

    scope.where(conversation_id: Conversation.where(contact_inbox_id: @conversation.contact_inbox_id).select(:id))
  end

  def whatsapp_contact_window?
    @conversation.inbox.channel_type == 'Channel::Whatsapp' && @conversation.contact_inbox_id.present?
  end
end
