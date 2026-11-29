/* eslint-disable no-alert -- Match the existing resource library's confirmation dialog. */
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import getURL from "discourse/lib/get-url";
import Composer from "discourse/models/composer";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import { resourceRoots } from "../../lib/resource-data.js";

export default class ResourceTopicBanner extends Component {
  @service siteSettings;
  @service currentUser;
  @service composer;
  @service store;
  @service router;
  @service("moddash-diagnostics") diagnostics;

  @tracked busy = false;
  @tracked actionError = null;

  get canManageResource() {
    return (
      this.isResourceTopic &&
      !this.topic?.deleted_at &&
      (this.currentUser?.staff ||
        this.currentUser?.admin ||
        this.currentUser?.moderator)
    );
  }

  get rootIds() {
    return resourceRoots(this.siteSettings).map((root) => root.id);
  }

  get topic() {
    return this.args.outletArgs?.model || this.args.model;
  }

  get resourceContext() {
    return this.topic?.moddashplugin_resource_context;
  }

  get category() {
    return this.topic?.category;
  }

  get isResourceTopic() {
    if (this.siteSettings.moddashplugin_enabled && this.resourceContext) {
      return true;
    }
    const cat = this.category;
    if (!this.siteSettings.moddashplugin_enabled || !cat) {
      return false;
    }
    let current = cat;
    while (current) {
      if (this.rootIds.includes(current.id)) {
        return true;
      }
      current = current.parentCategory;
    }
    return false;
  }

  get categoryBreadcrumbs() {
    if (this.resourceContext) {
      return this.resourceContext.breadcrumbs;
    }
    const crumbs = [];
    let current = this.category;
    while (current) {
      if (!this.rootIds.includes(current.id)) {
        crumbs.unshift(current);
      }
      current = current.parentCategory;
    }
    return crumbs;
  }

  get topicTitle() {
    return this.topic?.title || "";
  }

  get backUrl() {
    if (this.resourceContext) {
      return getURL(
        `/c/${this.resourceContext.root_slug}/${this.resourceContext.root_id}`
      );
    }
    let current = this.category;
    while (current) {
      if (this.rootIds.includes(current.id)) {
        return `/c/${current.slug}/${current.id}`;
      }
      current = current.parentCategory;
    }
    return "/c/resources/resource-library/10";
  }

  get firstPostContent() {
    return this.topic?.postStream?.posts?.[0]?.cooked || "";
  }

  @action
  async editResource() {
    if (!this.canManageResource || this.busy) {
      return;
    }

    const topic = this.topic;
    this.busy = true;
    this.actionError = null;
    try {
      // A topic opened at a later reply may not have its first post loaded.
      const result = await ajax(`/t/${topic.id}/1.json`);
      const firstPost = result.post_stream?.posts?.find(
        (post) => post.post_number === 1
      );
      if (!firstPost) {
        throw new Error("Resource first post is missing");
      }
      if (this.isDestroying || this.topic !== topic) {
        return;
      }

      const post =
        topic.postStream?.posts?.find((item) => item.id === firstPost.id) ||
        this.store.createRecord("post", firstPost);
      await this.composer.open({
        action: Composer.EDIT,
        topic,
        post,
        draftKey: topic.draft_key || `topic_${topic.id}`,
        draftSequence: topic.draft_sequence ?? 0,
      });
    } catch (error) {
      this.diagnostics.recordActionFailure(
        "edit",
        error,
        this.resourceContext?.root_id
      );
      if (!this.isDestroying && this.topic === topic) {
        this.actionError = i18n("moddashplugin.topic_actions.edit_failed");
      }
    } finally {
      if (!this.isDestroying) {
        this.busy = false;
      }
    }
  }

  @action
  async deleteResource() {
    if (!this.canManageResource || this.busy) {
      return;
    }
    const topic = this.topic;
    if (
      !confirm(
        i18n("moddashplugin.topic_actions.confirm_delete", {
          title: topic.title,
        })
      )
    ) {
      return;
    }

    const backUrl = this.backUrl;
    this.busy = true;
    this.actionError = null;
    try {
      await ajax(`/t/${topic.id}`, { type: "DELETE" });
      if (!this.isDestroying && this.topic === topic) {
        this.router.transitionTo(backUrl);
      }
    } catch (error) {
      this.diagnostics.recordActionFailure(
        "delete",
        error,
        this.resourceContext?.root_id
      );
      if (!this.isDestroying && this.topic === topic) {
        this.actionError = i18n("moddashplugin.topic_actions.delete_failed");
      }
    } finally {
      if (!this.isDestroying) {
        this.busy = false;
      }
    }
  }

  <template>
    {{#if this.isResourceTopic}}
      <div class="resource-topic-view">
        <a class="resource-topic-view__back" href={{this.backUrl}}>
          &lsaquo; Back to Resource Library
        </a>

        <div class="resource-topic-view__banner">
          <div class="resource-topic-view__banner-content">
            <div class="resource-topic-view__tags">
              {{#each this.categoryBreadcrumbs as |cat|}}
                <span class="resource-topic-view__tag">{{cat.name}}</span>
              {{/each}}
            </div>
            <h1 class="resource-topic-view__title">{{this.topicTitle}}</h1>
            {{#if this.canManageResource}}
              <div class="resource-topic-view__actions">
                <DButton
                  class="btn-default resource-topic-view__edit"
                  @action={{this.editResource}}
                  @disabled={{this.busy}}
                  @icon="pencil"
                  @label="moddashplugin.topic_actions.edit"
                />
                <DButton
                  class="btn-danger resource-topic-view__delete"
                  @action={{this.deleteResource}}
                  @disabled={{this.busy}}
                  @icon="trash-can"
                  @label="moddashplugin.topic_actions.delete"
                />
              </div>
            {{/if}}
          </div>
        </div>
        {{#if this.actionError}}
          <div class="alert alert-error" role="alert">{{this.actionError}}</div>
        {{/if}}
      </div>
    {{/if}}
  </template>
}
