class CardsController < ApplicationController
  include CardFilters

  before_action :set_card, only: %i[ edit update destroy move toggle_complete step_progress participate ]
  before_action :set_list_view, only: %i[ new edit create update ]
  before_action :authorize_completion!, only: :toggle_complete
  before_action :authorize_progress!, only: :step_progress
  before_action :authorize_destroy!, only: :destroy

  # Only these models may be linked to a card.
  REFERENCEABLE_TYPES = %w[Device IpAddress].freeze

  def index
    @board = Board.find(params[:board_id])
    set_card_filter_params
    @search = apply_card_filters(@board.cards).ransack(params[:q])
    @cards = @search.result.includes(:users, :referenceable).order(due_at: :asc, created_at: :desc)
  end

  def new
    @card = Card.new(list_id: params[:list_id])

    # Handle incoming polymorphic references (from Device/IP pages)
    if params[:referenceable_type] && params[:referenceable_id] &&
       REFERENCEABLE_TYPES.include?(params[:referenceable_type])
      @card.referenceable_type = params[:referenceable_type]
      @card.referenceable_id = params[:referenceable_id]

      ref_object = params[:referenceable_type].constantize.find(params[:referenceable_id])
      @card.title = "Issue with #{ref_object.respond_to?(:name) ? ref_object.name : ref_object.address}"
    end
  end

  def edit
    # Activity timeline, most recent first (names snapshotted at write
    # time, so rendering is a single query with no lookups).
    @activities = @card.activities.includes(:user).recent
  end

  def create
    @card = Card.new(card_params)

    if @card.save
      respond_to do |format|
        format.html { redirect_to board_path(@card.list.board), notice: "Task created." }
        format.turbo_stream do
          if request.headers["Turbo-Frame"].present?
            card_stream = if @list_view
              turbo_stream.prepend("cards-list", partial: "cards/card", locals: { card: @card, list_view: true, status: "all" })
            else
              turbo_stream.append(helpers.dom_id(@card.list, :cards), partial: "cards/card", locals: { card: @card })
            end
            empty_stream = turbo_stream.remove(helpers.dom_id(@card.list, :empty)) unless @list_view
            render turbo_stream: [
              # 1. Drop the empty-state if the column had one
              empty_stream,
              # 2. Put the card into the visible list
              card_stream,
              # 2. Close the modal by emptying the frame
              turbo_stream.update("modal", ""),
              # 3. Flash message
              turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Task created successfully." })
            ].compact
          else
            redirect_to board_path(@card.list.board), notice: "Task created.", status: :see_other
          end
        end
      end
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    # Store the old list ID in case they changed columns via the form dropdown
    old_list_id = @card.list_id

    if @card.update(card_params)
      respond_to do |format|
        format.html { redirect_to board_path(@card.list.board), notice: "Task updated." }
        format.turbo_stream do
          if request.headers["Turbo-Frame"].present?
            streams = [
              turbo_stream.update("modal", ""),
              turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Task updated successfully." })
            ]

            # The flat list has no columns, so it always refreshes the row.
            if @list_view
              streams << turbo_stream.replace(
                helpers.dom_id(@card),
                partial: "cards/card",
                locals: { card: @card, compact: true, list_view: true, status: "all" }
              )
            elsif old_list_id == @card.list_id
              streams << turbo_stream.replace(helpers.dom_id(@card), partial: "cards/card", locals: { card: @card })
            else
              streams << turbo_stream.remove(helpers.dom_id(@card))
              streams << turbo_stream.remove(helpers.dom_id(@card.list, :empty))
              streams << turbo_stream.append(helpers.dom_id(@card.list, :cards), partial: "cards/card", locals: { card: @card })
            end

            render turbo_stream: streams
          else
            redirect_to board_path(@card.list.board), notice: "Task updated.", status: :see_other
          end
        end
      end
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    board = @card.list.board
    @card.destroy

    respond_to do |format|
      format.html { redirect_to board_path(board), notice: "Task deleted." }
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.remove(helpers.dom_id(@card)),
          turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Task deleted." }),
          turbo_stream.update("modal", "") # Just in case deleted from within a modal
        ]
      end
    end
  end

  def move
    if @card.update(list_id: params[:list_id], position: params[:position])
      # The Board broadcasts_refreshes (Morphing) handles the remote sync
      head :ok
    else
      render json: { errors: @card.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  def toggle_complete
    board = @card.list.board

    if @card.completed?
      target = board.lists.where.not("lower(name) = ?", "done").order(:position).first
      return render_card_alert("Add another column before reopening tasks.") unless target

      @card.update!(list: target)
      notice = "Task reopened."
    else
      target = board.lists.find_by("lower(name) = ?", "done")
      return render_card_alert("Add a Done column before completing tasks.") unless target

      @card.update!(list: target)
      notice = "Task completed."
    end

    if list_view_request?
      if @card.completed? && params[:status] == "open"
        render turbo_stream: [
          turbo_stream.remove(helpers.dom_id(@card)),
          turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: notice })
        ]
      else
        render_card_stream(notice, list_view: true)
      end
    else
      render_card_move_stream(target, notice)
    end
  end

  def step_progress
    if @card.goal?
      delta = params[:delta].to_i.clamp(-1, 1)
      @card.update!(progress_count: (@card.progress_count + delta).clamp(0, @card.target_count))
    end
    render_card_stream("Progress updated.")
  end

  def participate
    participation = @card.card_participations.find_by(user: Current.user)

    if participation
      participation.destroy!
      log_card_activity(:unparticipated, { task_title: @card.title })
      notice = "Removed from participants."
    else
      @card.card_participations.create!(user: Current.user)
      log_card_activity(:participated, { task_title: @card.title })
      notice = "Participation logged."
    end

    render_card_stream(notice)
  end

  def select_assets
    @asset_type = params[:asset_type]

    case @asset_type
    when "Device"
      # Eager load department and branch for the smart label.
      # Capped: the combobox filters client-side, and unbounded lists
      # exhaust memory on large inventories.
      # NOTE: intentionally unscoped by status — maintenance tasks are
      # often *about* non-active devices (in repair, retired, lost).
      @assets = Device.includes(department: :branch).natural_order.limit(500).map do |d|
        [ "#{d.name} (#{d.department.branch.name} - #{d.department.name})", d.id ]
      end
      render_asset_options(assets: @assets, prompt: "Search by Hostname...")

    when "IpAddress"
      # Eager load subnet for the smart label (capped, see above).
      @assets = IpAddress.includes(:subnet).order(:address).limit(500).map do |ip|
        [ "#{ip.address} (#{ip.subnet.name})", ip.id ]
      end
      render_asset_options(assets: @assets, prompt: "Search by IP Address...")

    else
      render turbo_stream: turbo_stream.update("asset_options_frame", "")
    end
  end

  private

  def log_card_activity(action, metadata)
    CardActivity.insert!({
      card_id: @card.id,
      user_id: Current.user&.id,
      action: CardActivity.actions.fetch(action),
      metadata: metadata,
      created_at: Time.current,
      updated_at: Time.current
    })
  end

  def render_card_move_stream(list, notice)
    respond_to do |format|
      format.html { redirect_to board_path(@card.list.board), notice: notice }
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.remove(helpers.dom_id(@card)),
          turbo_stream.remove(helpers.dom_id(list, :empty)),
          turbo_stream.append(helpers.dom_id(list, :cards), partial: "cards/card", locals: { card: @card }),
          turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: notice })
        ]
      end
    end
  end

  def render_card_alert(message)
    respond_to do |format|
      format.html { redirect_to board_path(@card.list.board), alert: message }
      format.turbo_stream do
        render turbo_stream: turbo_stream.update(
          "flash_messages", partial: "shared/flash", locals: { notice: nil, alert: message }
        )
      end
    end
  end

  def render_card_stream(notice, list_view: false)
    locals = {
      card: @card,
      compact: list_view,
      list_view: list_view,
      status: (params[:status].presence || "all")
    }

    respond_to do |format|
      format.html { redirect_to board_path(@card.list.board), notice: notice }
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace(helpers.dom_id(@card), partial: "cards/card", locals: locals),
          turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: notice })
        ]
      end
    end
  end

  def render_asset_options(assets:, prompt:)
    if (frame_id = request.headers["Turbo-Frame"].presence)
      render turbo_stream: turbo_stream.update(frame_id, partial: "cards/asset_selectors/asset_combobox", locals: { assets: assets, prompt: prompt })
    else
      render partial: "cards/asset_selectors/asset_combobox", locals: { assets: assets, prompt: prompt }
    end
  end

  def set_card
    @card = Card.find(params[:id])
  end

  def set_list_view
    @list_view = params[:view] == "list"
  end

  def list_view_request?
    params[:view] == "list" || request.headers["Turbo-Frame"] == "cards_list"
  end

  def authorize_completion!
    return if @card.completable_by?(Current.user)

    redirect_back_or_to board_path(@card.list.board), alert: "Permission denied."
  end

  def authorize_progress!
    return if Current.user.admin? || @card.users.exists?(id: Current.user.id)

    redirect_back_or_to board_path(@card.list.board), alert: "Permission denied."
  end

  def authorize_destroy!
    return if Current.user.admin?

    redirect_back_or_to board_path(@card.list.board), alert: "Permission denied."
  end

  def card_params
    params.require(:card).permit(
      :title, :description, :priority, :list_id, :due_at, :target_count,
      :referenceable_type, :referenceable_id, user_ids: []
    )
  end
end
