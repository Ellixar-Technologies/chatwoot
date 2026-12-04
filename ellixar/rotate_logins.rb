# Gives every user a new password, signs everyone out, and replaces every API access token.
# Use it after a leak. Run it once on the server, after the upgrade:
#
#   bundle exec rails runner ellixar/rotate_logins.rb
#
# It prints each new password once. Send each person theirs privately, then clear the
# terminal. Old API tokens stop working, so anything that used one (a bot, a script,
# an integration) needs the new token from Profile settings.

require 'securerandom'

def new_password
  # 16 random letters and digits, plus one of each kind so every strength rule passes.
  "#{SecureRandom.alphanumeric(16)}Ab3#"
end

puts "email\ttype\tnew password"
User.find_each do |user|
  password = new_password
  user.password = password
  user.password_confirmation = password
  user.tokens = {} # signs the user out of every browser and phone
  user.save!
  puts "#{user.email}\t#{user.type || 'User'}\t#{password}"
end

count = 0
AccessToken.find_each do |token|
  token.regenerate_token
  count += 1
end
puts "API access tokens replaced: #{count}"
