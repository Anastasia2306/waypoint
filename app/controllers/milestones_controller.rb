class MilestonesController < ApplicationController
  include ProjectAccess

  before_action :set_project

  # Вехи добавляет студент этой работы
  def create
    return deny_access("Вехи добавляет студент этой работы.") unless project_student?(@project)

    @milestone = @project.milestones.build(milestone_params)

    if @milestone.save
      respond_to do |format|
        format.html do
          redirect_to research_project_path(@project, anchor: "milestone-#{@milestone.id}"), notice: "Веха добавлена."
        end
        format.turbo_stream # create.turbo_stream.erb сбрасывает форму
      end
    else
      respond_to do |format|
        format.html { redirect_to @project, alert: @milestone.errors.full_messages.to_sentence }
        format.turbo_stream { render :create, status: :unprocessable_entity }
      end
    end
  end

  # Студент сдаёт веху на проверку
  def submit
    return deny_access("Сдавать вехи на проверку может студент этой работы.") unless project_student?(@project)

    change_state(:submit!, "Веха сдана на проверку.")
  end

  # Научник принимает веху
  def accept
    return deny_access("Принимать вехи может научник этой работы.") unless project_supervisor?(@project)

    change_state(:accept!, "Веха принята.")
  end

  # Научник возвращает веху с пояснением
  def request_changes
    return deny_access("Возвращать вехи может научник этой работы.") unless project_supervisor?(@project)

    change_state(:request_changes!, "Веха возвращена на доработку.",
                 comment: params[:comment].to_s.strip, by: Current.user)
  end

  # Turbo Frame: комментарии к вехе подгружаются, когда блок раскрывают
  def comments
    @milestone = @project.milestones.find(params[:id])
    @notes = @milestone.progress_notes.includes(:author).order(:created_at)
  end

  private

  # Выполняет переход состояния. Правила переходов знает модель,
  # поэтому здесь только ответ пользователю.
  def change_state(action, success_message, **options)
    milestone = @project.milestones.find(params[:id])
    milestone.public_send(action, **options)

    respond_to do |format|
      format.html do
        redirect_to research_project_path(@project, anchor: "milestone-#{milestone.id}"), notice: success_message
      end
      # Саму веху у всех обновляет рассылка (ProjectBroadcaster)
      format.turbo_stream { head :no_content }
    end
  rescue Milestone::InvalidTransition => error
    redirect_to research_project_path(@project, anchor: "milestone-#{params[:id]}"), alert: error.message
  end

  def milestone_params
    params.expect(milestone: [ :title, :kind, :due_on ])
  end
end
