class AddTaskSemanticsToCards < ActiveRecord::Migration[8.1]
  def change
    add_column :cards, :completed_at, :datetime
    add_column :cards, :due_at, :datetime
    add_column :cards, :target_count, :integer
    add_column :cards, :progress_count, :integer, default: 0, null: false
    add_index :cards, :completed_at
    add_index :cards, :due_at

    create_table :card_participations do |t|
      t.references :card, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :card_participations, [ :card_id, :user_id ], unique: true
  end
end
