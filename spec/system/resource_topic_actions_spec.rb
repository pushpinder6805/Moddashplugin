# frozen_string_literal: true

RSpec.describe "Resource topic actions" do
  fab!(:admin)
  fab!(:moderator)
  fab!(:root, :category)
  fab!(:child) { Fabricate(:category, parent_category_id: root.id) }
  fab!(:resource) { Fabricate(:post, topic: Fabricate(:topic, category: child)) }

  let(:composer) { PageObjects::Components::Composer.new }

  before do
    SiteSetting.moddashplugin_enabled = true
    SiteSetting.moddashplugin_root_category_ids = root.id.to_s
  end

  shared_examples "staff resource actions" do
    it "edits the resource from its topic page" do
      visit(resource.topic.url)
      find(".resource-topic-view__edit").click
      expect(composer).to be_opened
      expect(composer).to have_value(resource.raw)
      composer.fill_content("Updated resource content from its own topic page.")
      composer.submit
      expect(composer).to be_closed
      expect(resource.reload.raw).to eq("Updated resource content from its own topic page.")
    end

    it "keeps the resource when deletion is cancelled, then deletes and returns to the library" do
      visit(resource.topic.url)
      dismiss_confirm { find(".resource-topic-view__delete").click }
      expect(page).to have_css(".resource-topic-view__title", text: resource.topic.title)
      expect(resource.topic.reload.deleted_at).to be_nil

      accept_confirm { find(".resource-topic-view__delete").click }
      expect(page).to have_css(".resource-library")
      expect(resource.topic.reload.deleted_at).to be_present
      expect(page).to have_no_css(".category-node__topic-link", text: resource.topic.title)
    end
  end

  context "as an admin" do
    before { sign_in(admin) }

    include_examples "staff resource actions"

    it "does not add actions to ordinary topics or when the plugin is disabled" do
      ordinary_post = Fabricate(:post)
      visit(ordinary_post.topic.url)
      expect(page).to have_css("#post_1")
      expect(page).to have_no_css(".resource-topic-view__actions")

      SiteSetting.moddashplugin_enabled = false
      visit(resource.topic.url)
      expect(page).to have_css("#post_1")
      expect(page).to have_no_css(".resource-topic-view__actions")
    end
  end

  context "as a moderator" do
    before { sign_in(moderator) }

    include_examples "staff resource actions"
  end

  it "hides resource actions from members, including the resource author" do
    sign_in(resource.user)
    visit(resource.topic.url)
    expect(page).to have_css(".resource-topic-view__title", text: resource.topic.title)
    expect(page).to have_no_css(".resource-topic-view__actions")
  end

  it "hides resource actions from anonymous visitors" do
    visit(resource.topic.url)
    expect(page).to have_css(".resource-topic-view__title", text: resource.topic.title)
    expect(page).to have_no_css(".resource-topic-view__actions")
  end
end
