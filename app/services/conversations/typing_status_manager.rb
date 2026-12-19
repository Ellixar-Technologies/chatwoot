class Conversations::TypingStatusManager
  include Events::Types

  WHATSAPP_TYPING_INDICATOR_INTERVAL = 20.seconds.to_i

  attr_reader :conversation, :user, :params

  def initialize(conversation, user, params)
    @conversation = conversation
    @user = user
    @params = params
  end

  def trigger_typing_event(event, is_private)
    Rails.configuration.dispatcher.dispatch(event, Time.zone.now, conversation: @conversation, user: @user, is_private: is_private)
  end

  def toggle_typing_status
    case params[:typing_status]
    when 'on'
      trigger_typing_event(CONVERSATION_TYPING_ON, params[:is_private])
      show_whatsapp_typing_indicator
    when 'off'
      trigger_typing_event(CONVERSATION_TYPING_OFF, params[:is_private])
    end
    # Return the head :ok response from the controller
  end

  private

  # WhatsApp Cloud shows "typing..." to the customer; it lasts about 25 seconds, so one request per 20 seconds is enough.
  def show_whatsapp_typing_indicator
    return if ActiveModel::Type::Boolean.new.cast(params[:is_private])
    return unless whatsapp_cloud_conversation?

    key = format(Redis::RedisKeys::WHATSAPP_TYPING_INDICATOR, conversation_id: conversation.id)
    return unless Redis::Alfred.set(key, 1, nx: true, ex: WHATSAPP_TYPING_INDICATOR_INTERVAL)

    Channels::Whatsapp::TypingIndicatorJob.perform_later(conversation)
  rescue StandardError => e
    Rails.logger.warn("[WHATSAPP_TYPING_INDICATOR] conversation_id=#{conversation.id} error=#{e.class}: #{e.message}")
  end

  def whatsapp_cloud_conversation?
    channel = conversation.inbox.channel
    channel.is_a?(Channel::Whatsapp) && channel.provider == 'whatsapp_cloud'
  end
end
