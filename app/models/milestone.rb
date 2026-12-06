class Milestone < ApplicationRecord
  DUE_SOON_DAYS = 7

  # Действие недопустимо из текущего состояния вехи
  class InvalidTransition < StandardError; end

  belongs_to :research_project, inverse_of: :milestones
  has_many :progress_notes, dependent: :destroy

  enum :kind, {
    stage: 0,       # этап работы
    review: 1,      # отзыв / рецензия
    conference: 2,  # выступление
    defense: 3      # защита
  }, validate: true

  # Цикл проверки: в работе -> сдана -> принята или возвращена -> сдана снова
  enum :check_status, { working: 0, submitted: 1, returned: 2, accepted: 3 }, prefix: :check, validate: true

  validates :title, presence: true, length: { maximum: 200 }
  validates :due_on, presence: true
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :completed_on_not_in_future

  before_validation :sync_check_status

  after_create_commit :broadcast_created
  after_update_commit :broadcast_state_change, if: :saved_change_to_check_status?

  scope :pending, -> { where(completed_on: nil) }
  scope :completed, -> { where.not(completed_on: nil) }
  # Сданные на проверку вехи не просрочены: решение за научником
  scope :overdue, -> { pending.where.not(check_status: "submitted").where(due_on: ...Date.current) }
  scope :due_soon, lambda { |days = DUE_SOON_DAYS|
    pending.where.not(check_status: "submitted").where(due_on: Date.current..(Date.current + days))
  }

  # Веха считается завершённой, когда научник её принял
  def completed?
    completed_on.present?
  end

  # Срок прошёл, а веха не закрыта и не ждёт проверки
  def overdue?(today = Date.current)
    !completed? && !check_submitted? && due_on.present? && due_on < today
  end

  # Срок в ближайшие N дней (включая сегодня), веха не закрыта и не ждёт проверки
  def due_soon?(today = Date.current, days: DUE_SOON_DAYS)
    !completed? && !check_submitted? && due_on.present? && due_on.between?(today, today + days)
  end

  def days_left(today = Date.current)
    (due_on - today).to_i
  end

  # Студент сдаёт веху на проверку (из «в работе» или «возвращена»)
  def submit!
    unless check_working? || check_returned?
      raise InvalidTransition, "Сдать можно только веху в работе или возвращённую на доработку."
    end

    update!(check_status: :submitted, submitted_at: Time.current)
  end

  # Научник принимает сданную веху: появляется дата закрытия, прогресс растёт
  def accept!
    raise InvalidTransition, "Принять можно только веху, сданную на проверку." unless check_submitted?

    update!(check_status: :accepted, completed_on: Date.current, reviewed_at: Time.current)
  end

  # Научник возвращает сданную веху и объясняет, что исправить.
  # Пояснение сохраняется как комментарий к вехе.
  def request_changes!(comment:, by:)
    raise InvalidTransition, "Вернуть можно только веху, сданную на проверку." unless check_submitted?
    raise InvalidTransition, "Укажите, что нужно доработать." if comment.blank?

    transaction do
      update!(check_status: :returned, reviewed_at: Time.current)
      progress_notes.create!(research_project: research_project, author: by,
                             body: "Возвращено на доработку: #{comment}")
    end
  end

  # Принять веху в обход проверки (нужно сидам и тестам)
  def complete!(on: Date.current)
    update!(completed_on: on)
  end

  def reopen!
    update!(completed_on: nil)
  end

  private

  # Держит статус проверки и дату закрытия согласованными
  def sync_check_status
    if completed_on.present?
      self.check_status = :accepted
    elsif check_accepted?
      self.check_status = :working
    end
  end

  def broadcast_created
    ProjectBroadcaster.new(research_project).milestone_created(self)
  end

  def broadcast_state_change
    ProjectBroadcaster.new(research_project).milestone_changed(self)
  end

  def completed_on_not_in_future
    return if completed_on.nil? || completed_on <= Date.current

    errors.add(:completed_on, "не может быть в будущем")
  end
end
