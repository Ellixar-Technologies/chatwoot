class Channels::Whatsapp::TypingIndicatorJob < ApplicationJob
  queue_as :high

  def perform(conversation)
    channel = conversation.inbox.channel
    return unless channel.is_a?(Channel::Whatsapp) && channel.provider == 'whatsapp_cloud'

    message = conversation.messages.incoming.where.not(source_id: [nil, '']).reorder(created_at: :desc).first
    return if message.blank?

    channel.provider_service.send_typing_indicator(message.source_id)
  rescue StandardError => e
    # The indicator is cosmetic, so a failed request is logged and never retried.
    Rails.logger.warn("[WHATSAPP_TYPING_INDICATOR] conversation_id=#{conversation.id} error=#{e.class}: #{e.message}")
  end
end
