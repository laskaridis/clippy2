module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_logged_in_user || reject_unauthorized_connection
    end

    private
      # Devise's hooks throw :warden when a login is no longer valid, e.g. after the session timeout.
      def find_logged_in_user
        user = nil
        catch(:warden) { user = env["warden"].user(:user) }
        user
      end
  end
end
