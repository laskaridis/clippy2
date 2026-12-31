require "rails_helper"

RSpec.describe "Showing labels", :aggregate_failures, type: :request do
  let(:me) { create_confirmed_user }
  let(:someone_else) { create_confirmed_user(email: "other@example.com") }
  let!(:first) { create_clippings(me, count: 1).first }
  let!(:second) { create_clippings(me, count: 1).first }

  before { sign_in me }

  describe "on the clippings" do
    it "has them in alphabetical order, and none on a clipping without labels" do
      [ "Zebra", "Άρθρα", "écru", "αθήνα", "Ideas" ].each { |name| first.add_labels(name) }

      expect(labels_on_page(first)).to eq([ "écru", "Ideas", "Zebra", "αθήνα", "Άρθρα" ])
      expect(labels_on_page(second)).to be_empty
    end

    it "has them on the second page too" do
      first.add_labels("Ruby")
      create_clippings(me, count: 20)

      expect(labels_on_page(first, page: 2)).to eq([ "Ruby" ])
    end

    it "never has another user's" do
      create_clippings(someone_else, count: 1).first.add_labels("Secret")

      get root_path

      expect(response.body).not_to include("Secret")
    end

    it "has one with markup literally" do
      first.add_labels("<script>alert(1)</script>")

      expect(labels_on_page(first)).to eq([ "<script>alert(1)</script>" ])
      expect(answer).to have_no_css("article script", visible: :all)
    end

    it "has a named remove button with a tooltip on each" do
      %w[ Ruby Work ].each { |name| first.add_labels(name) }

      get root_path

      %w[ Ruby Work ].each do |name|
        expect(answer.find_button("Remove #{name} from this clipping")[:title]).to eq("Remove from this clipping")
      end
    end
  end

  describe "in the label list" do
    describe "with labels on this clipping, on another and on none" do
      before do
        first.add_labels("Ruby")
        second.add_labels("écru")
        [ "αθήνα", "Zebra", "Ideas" ].each { |name| me.labels.create!(name:) }
        open_label_list(first)
      end

      it "has them all in alphabetical order, with those on the clipping marked as added" do
        expect(label_list).to eq([ "écru", "Ideas", "Ruby Added", "Zebra", "αθήνα" ])
      end

      it "has those on the clipping checked and disabled, and lets me choose the others" do
        expect(answer).to have_checked_field("Ruby", disabled: true)
          .and have_unchecked_field(type: "checkbox", count: 4)
      end

      it "has a delete button with a tooltip on each" do
        [ "écru", "Ideas", "Ruby", "Zebra", "αθήνα" ].each do |name|
          expect(answer.find_button("Delete the label #{name}")[:title]).to eq("Delete label")
        end
      end
    end

    it "lets me choose a label on a clipping that does not have it" do
      first.add_labels("Ruby")

      open_label_list(second)

      expect(label_list).to eq([ "Ruby" ])
      expect(answer).to have_unchecked_field("Ruby")
    end

    it "has only mine" do
      %w[ Ideas Secret ].each { |name| someone_else.labels.create!(name:) }
      me.labels.create!(name: "Ideas")

      open_label_list(first)

      expect(label_list).to eq([ "Ideas" ])
    end

    it "has one with markup literally" do
      first.add_labels("<script>alert(1)</script>")

      open_label_list(second)

      expect(label_list).to eq([ "<script>alert(1)</script>" ])
      expect(answer).to have_no_css("script", visible: :all)
    end
  end

  describe "in the confirmation of deleting one" do
    def expect_effect(name, effect)
      open_label_list(second)
      expect(confirmation_of_deleting(name)).to eq(%(Delete the label "#{name}"? #{effect} This cannot be undone.))
    end

    it "tells how many clippings have the label, on all pages" do
      [ first, *create_clippings(me, count: 21).last(3) ].each { |clipping| clipping.add_labels("Ruby") }

      expect_effect("Ruby", "It will also be removed from 4 clippings.")
    end

    it "tells when one clipping has the label" do
      first.add_labels("Ruby")

      expect_effect("Ruby", "It will also be removed from 1 clipping.")
    end

    it "tells when no clipping has the label" do
      me.labels.create!(name: "Ruby")

      expect_effect("Ruby", "No clippings have it.")
    end

    it "is right after removing the label from a clipping" do
      ruby = [ first, second ].map { |clipping| clipping.add_labels("Ruby").first }.first

      delete clipping_label_path(second, ruby), headers: LabelAnswers::TURBO_STREAM

      expect_effect("Ruby", "It will also be removed from 1 clipping.")
    end

    it "is right after deleting the clipping" do
      first.add_labels("Ruby")

      delete clipping_path(first), headers: LabelAnswers::TURBO_STREAM

      expect_effect("Ruby", "No clippings have it.")
    end
  end
end
