class AddCheckStatusToMilestones < ActiveRecord::Migration[8.1]
  def change
    add_column :milestones, :check_status, :integer, null: false, default: 0
    add_column :milestones, :submitted_at, :datetime
    add_column :milestones, :reviewed_at, :datetime
    add_index :milestones, :check_status

    reversible do |direction|
      direction.up do
        # Уже закрытые вехи считаем принятыми
        execute "UPDATE milestones SET check_status = 3 WHERE completed_on IS NOT NULL"
      end
    end
  end
end
