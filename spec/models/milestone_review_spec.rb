require "rails_helper"

RSpec.describe Milestone do
  let(:project) { create_project }
  let(:milestone) { create_milestone(project: project, due_on: Date.current + 10) }

  describe "#submit!" do
    context "когда веха в работе" do
      it "переводит её на проверку и запоминает время сдачи" do
        milestone.submit!

        expect(milestone).to be_check_submitted
        expect(milestone.submitted_at).to be_present
        expect(milestone).not_to be_completed
      end
    end

    context "когда веха возвращена на доработку" do
      it "позволяет сдать её снова" do
        milestone.update!(check_status: :returned)

        milestone.submit!

        expect(milestone).to be_check_submitted
      end
    end

    context "когда веха уже принята" do
      it "выбрасывает ошибку недопустимого перехода" do
        milestone.complete!

        expect { milestone.submit! }.to raise_error(Milestone::InvalidTransition)
      end
    end
  end

  describe "#accept!" do
    context "когда веха сдана" do
      it "принимает её: появляется дата закрытия и растёт прогресс" do
        milestone.submit!

        milestone.accept!

        expect(milestone).to be_check_accepted
        expect(milestone.completed_on).to eq(Date.current)
        expect(milestone.reviewed_at).to be_present
        expect(project.reload.progress_percent).to eq(100)
      end
    end

    context "когда веха ещё не сдана" do
      it "не позволяет принять её" do
        expect { milestone.accept! }.to raise_error(Milestone::InvalidTransition)
        expect(milestone.reload).to be_check_working
      end
    end
  end

  describe "#request_changes!" do
    before { milestone.submit! }

    context "когда научник объясняет, что доработать" do
      it "возвращает веху и оставляет его комментарий в истории" do
        expect { milestone.request_changes!(comment: "Добавьте выводы", by: project.supervisor) }
          .to change(ProgressNote, :count).by(1)

        note = ProgressNote.last
        expect(milestone).to be_check_returned
        expect(note.author).to eq(project.supervisor)
        expect(note.milestone).to eq(milestone)
        expect(note.body).to include("Добавьте выводы")
      end
    end

    context "когда комментария нет" do
      it "не возвращает веху" do
        expect { milestone.request_changes!(comment: "  ", by: project.supervisor) }
          .to raise_error(Milestone::InvalidTransition)

        expect(milestone.reload).to be_check_submitted
      end
    end
  end

  describe "сроки сданной вехи" do
    context "когда веха сдана после наступления срока" do
      it "не считается просроченной, пока научник не принял решение" do
        late = create_milestone(project: project, due_on: Date.current - 2)

        late.submit!

        expect(late).not_to be_overdue
        expect(Milestone.overdue).not_to include(late)
      end
    end

    context "когда срок через три дня, а веха сдана" do
      it "не считается горящей" do
        soon = create_milestone(project: project, due_on: Date.current + 3)

        soon.submit!

        expect(soon).not_to be_due_soon
      end
    end
  end

  describe "влияние на работу" do
    context "когда единственная веха ждёт проверки" do
      it "прогресс не растёт, работа не проседает, веха видна в счётчике" do
        milestone.submit!

        expect(project.reload.progress_percent).to eq(0)
        expect(project.status).to eq(:ontrack)
        expect(project.awaiting_review_count).to eq(1)
      end
    end

    context "когда веха возвращена на доработку" do
      it "попадает в счётчик возвращённых" do
        milestone.submit!
        milestone.request_changes!(comment: "Переделать", by: project.supervisor)

        expect(project.reload.returned_count).to eq(1)
      end
    end
  end
end
