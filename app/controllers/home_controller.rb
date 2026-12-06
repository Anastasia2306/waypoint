class HomeController < ApplicationController
  STATUS_ORDER = [ :stalled, :burning, :ontrack, :idle, :done ].freeze
  FAR_FUTURE = Date.new(9999, 12, 31)

  def index
    projects = Current.user.visible_projects
                      .includes(:student, :supervisor, :milestones, :progress_notes)
                      .to_a

    # Сначала то, что проседает и горит
    @projects = projects.sort_by do |project|
      [ STATUS_ORDER.index(project.status), project.next_milestone&.due_on || FAR_FUTURE ]
    end

    statuses = @projects.map(&:status)
    @burning = statuses.count(:burning)
    @stalled = statuses.count(:stalled)
    milestones = @projects.flat_map { |project| project.milestones.to_a }

    @stats = [
      { label: "Горит", value: @burning, hint: "веха в ближайшие 7 дней", status: :burning },
      { label: "Проседает", value: @stalled, hint: "просрочка или 14+ дней без движения", status: :stalled },
      { label: "Вех принято", value: milestones.count(&:completed?), hint: "по всем работам", status: :done },
      { label: "Работ всего", value: @projects.size, hint: "под вашим наблюдением", status: :ontrack },
      review_stat(milestones)
    ]

    upcoming = @projects.map { |project| [ project, project.next_milestone ] }
    upcoming = upcoming.select { |_project, milestone| milestone }
    @deadlines = upcoming.sort_by { |_project, milestone| milestone.due_on }.first(5)
  end

  private

  def review_stat(milestones)
    if Current.user.student?
      { label: "Вернули на доработку", value: milestones.count(&:check_returned?),
        hint: "исправьте и сдайте снова", status: :burning }
    else
      { label: "На проверке", value: milestones.count(&:check_submitted?),
        hint: "ждут решения научника", status: :ontrack }
    end
  end
end
