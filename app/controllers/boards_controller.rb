class BoardsController < ApplicationController
  include CardFilters

  before_action :set_board, only: %i[ show edit update destroy ]

  def index
    @boards = Board.includes(lists: :cards).order(created_at: :asc)
    @board = Board.new # For the modal/form initialization
  end

  def show
    @board = Board.find(params[:id])

    # 1. Apply status/time filters, then Ransack on the remaining cards
    set_card_filter_params
    @search = apply_card_filters(@board.cards).ransack(params[:q])

    # 2. Get filtered cards and group them by their list_id in memory
    # We search title, description, linked device name, and linked IP address string
    @filtered_cards = @search.result
                             .includes(:users, :referenceable)
                             .order(position: :asc)
                             .group_by(&:list_id)

    @lists = @board.lists.order(position: :asc)

    # Board-wide activity feed (latest first). Snapshot metadata keeps
    # this to one query regardless of renames or deletions.
    @board_activities = CardActivity.joins(:card)
                                    .where(cards: { list_id: @board.lists.select(:id) })
                                    .includes(:user)
                                    .recent
                                    .limit(15)

    render :show, locals: { board: @board, search: @search, filtered_cards: @filtered_cards }
  end

  def new
    @board = Board.new
  end

  def edit
  end

  def create
    @board = Board.new(board_params)

    if @board.save
      # Auto-create default columns
      [ "To Do", "In Progress", "Done" ].each { |name| @board.lists.create!(name: name) }

      respond_to do |format|
        format.html { redirect_to boards_path, notice: "Board created." }
        format.turbo_stream do
          if request.headers["Turbo-Frame"].present?
            render turbo_stream: [
              turbo_stream.prepend("boards-grid", partial: "boards/board", locals: { board: @board }),
              turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Board created successfully." })
            ]
          else
            redirect_to boards_path, notice: "Board created.", status: :see_other
          end
        end
      end
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if @board.update(board_params)
      respond_to do |format|
        format.html { redirect_to boards_path, notice: "Board updated." }
        format.turbo_stream do
          if request.headers["Turbo-Frame"].present?
            render turbo_stream: [
              turbo_stream.replace(helpers.dom_id(@board), partial: "boards/board", locals: { board: @board }),
              turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Board updated successfully." })
            ]
          else
            redirect_to boards_path, notice: "Board updated.", status: :see_other
          end
        end
      end
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @board.destroy
    respond_to do |format|
      format.html { redirect_to boards_path, notice: "Board deleted." }
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.remove(helpers.dom_id(@board)),
          turbo_stream.update("flash_messages", partial: "shared/flash", locals: { notice: "Board deleted." })
        ]
      end
    end
  end

  private

  def set_board
    @board = Board.find(params[:id])
  end

  def board_params
    params.require(:board).permit(:name, :description)
  end
end
