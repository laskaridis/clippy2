module RuboCop
  module Cop
    module Clippy
      # Flags emails sent outside a background job.
      class DeliverLater < Base
        MSG = "Send the email with `deliver_later`. `%<method>s` holds up the request, and the metrics miss " \
          "the email if it fails.".freeze
        RESTRICT_ON_SEND = %i[ deliver_now deliver_now! ].freeze

        def on_send(node)
          flag(node.loc.selector, node.method_name)
        end
        alias on_csend on_send

        # Finds messages.each(&:deliver_now).
        def on_block_pass(node)
          argument = node.children.first
          flag(argument, argument.value) if argument&.sym_type?
        end

        private

        def flag(location, method)
          add_offense(location, message: format(MSG, method:)) if RESTRICT_ON_SEND.include?(method)
        end
      end
    end
  end
end
