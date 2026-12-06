require "rails_helper"

RSpec.describe "Проверка вех", type: :request do
  let(:supervisor) { create_user(role: :supervisor) }
  let(:student) { create_user(role: :student) }
  let!(:project) { create_project(student: student, supervisor: supervisor) }
  let!(:milestone) { create_milestone(project: project, title: "Глава 1", due_on: Date.current + 5) }

  describe "полный цикл проверки" do
    context "когда научник сначала возвращает веху, а потом принимает" do
      it "проходит: сдача, возврат с комментарием, повторная сдача, принятие" do
        # Студент сдаёт веху
        sign_in(student)
        patch submit_research_project_milestone_path(project, milestone)
        expect(milestone.reload).to be_check_submitted

        # Научник возвращает с пояснением
        sign_out
        sign_in(supervisor)
        patch request_changes_research_project_milestone_path(project, milestone), params: { comment: "Добавьте выводы" }
        expect(milestone.reload).to be_check_returned
        expect(project.progress_notes.last.body).to include("Добавьте выводы")

        # Студент исправляет и сдаёт снова
        sign_out
        sign_in(student)
        patch submit_research_project_milestone_path(project, milestone)
        expect(milestone.reload).to be_check_submitted

        # Научник принимает
        sign_out
        sign_in(supervisor)
        patch accept_research_project_milestone_path(project, milestone)
        expect(milestone.reload).to be_completed
        expect(project.reload.progress_percent).to eq(100)
        expect(project.status).to eq(:done)
      end
    end
  end

  describe "ветка: пользователь без прав" do
    context "когда студент пытается принять свою веху" do
      it "получает отказ, веха остаётся на проверке" do
        milestone.submit!
        sign_in(student)

        patch accept_research_project_milestone_path(project, milestone)

        expect(response).to redirect_to(root_path)
        expect(flash[:alert]).to eq("Принимать вехи может научник этой работы.")
        expect(milestone.reload).to be_check_submitted
      end
    end

    context "когда научник пытается сдать веху за студента" do
      it "получает отказ" do
        sign_in(supervisor)

        patch submit_research_project_milestone_path(project, milestone)

        expect(flash[:alert]).to eq("Сдавать вехи на проверку может студент этой работы.")
        expect(milestone.reload).to be_check_working
      end
    end

    context "когда научник чужой работы пытается принять веху" do
      it "получает 404" do
        milestone.submit!
        sign_in(create_user(role: :supervisor))

        patch accept_research_project_milestone_path(project, milestone)

        expect(response).to have_http_status(:not_found)
        expect(milestone.reload).to be_check_submitted
      end
    end
  end

  describe "ветка: действие недопустимо в текущем состоянии" do
    context "когда научник принимает веху, которую ещё не сдали" do
      it "видит сообщение об ошибке, статус не меняется" do
        sign_in(supervisor)

        patch accept_research_project_milestone_path(project, milestone)

        expect(flash[:alert]).to eq("Принять можно только веху, сданную на проверку.")
        expect(milestone.reload).to be_check_working
      end
    end

    context "когда научник возвращает веху без пояснения" do
      it "веха остаётся на проверке" do
        milestone.submit!
        sign_in(supervisor)

        patch request_changes_research_project_milestone_path(project, milestone), params: { comment: "" }

        expect(flash[:alert]).to eq("Укажите, что нужно доработать.")
        expect(milestone.reload).to be_check_submitted
      end
    end

    context "когда студент сдаёт уже принятую веху" do
      it "получает сообщение об ошибке" do
        milestone.complete!
        sign_in(student)

        patch submit_research_project_milestone_path(project, milestone)

        expect(flash[:alert]).to eq("Сдать можно только веху в работе или возвращённую на доработку.")
      end
    end
  end
end
