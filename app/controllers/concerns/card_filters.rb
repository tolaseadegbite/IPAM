module CardFilters
  extend ActiveSupport::Concern

  STATUSES = %w[ all open done ].freeze
  FILTERS = %w[ all mine overdue due_today ].freeze

  private

    def set_card_filter_params
      @status = STATUSES.include?(params[:status]) ? params[:status] : "all"
      @filter = FILTERS.include?(params[:filter]) ? params[:filter] : "all"
    end

    def apply_card_filters(scope)
      scope = scope.done if @status == "done"
      scope = scope.open if @status == "open"

      case @filter
      when "mine" then scope.mine(Current.user)
      when "overdue" then scope.overdue
      when "due_today" then scope.due_today
      else scope
      end
    end
end
