IMAGE_PREFIX	?= localhost
RUNTIMES	:= vulkan rocm oneapi openvino
ROCM_PACKAGES	:= amdrocm{,-core-sdk}????-gfx1151

# common container options
dev  := --device /dev/dri
grps := --group-add video --group-add render --group-add sudo
sec  := --security-opt seccomp=unconfined

# GH token for lemonade-server
gh_tok := $(shell gh auth token 2>/dev/null || true)
ifeq ($(gh_tok)$(filter help,$(MAKECMDGOALS)),)
  $(error "gh: not authenticated, please login")
endif
secmnt := --secret id=GITHUB_TOKEN,env=GITHUB_TOKEN

# backend specific options
vulkan_opts   := $(dev) $(grps) $(sec)
rocm_opts     := $(dev) --device /dev/kfd $(grps) $(sec)
openvino_opts := $(dev) $(grps) $(sec) --env=GGML_OPENVINO_DEVICE=GPU --env=GGML_OPENVINO_STATEFUL_EXECUTION=1

# $(1) = image base name, $(2) = options
define PODMAN_BUILD
	GITHUB_TOKEN=$(gh_tok) podman build --pull=newer $(secmnt) -t $(IMAGE_PREFIX)/build-$(1):latest $(2) -f Containerfile.$(1) .
endef

# $(1) = container base name, $(2) = image base name, $(3) = options
define TOOLBOX_CREATE
	podman container exists build-$(1) || toolbox create --image $(IMAGE_PREFIX)/build-$(2) build-$(1) -- $(3)
endef

# $(1) = container base name, $(2) = command to run
define TOOLBOX_RUN
	toolbox run --container build-$(1) $(2)
	podman stop build-$(1)
endef

# formatting
GREEN	:= \e[32m
BOLD	:= \e[1m
CLEAR	:= \e[0;0m

.PHONY: all $(RUNTIMES) rocm-nightly help

vulkan:
	$(call PODMAN_BUILD,$@)
	$(call TOOLBOX_CREATE,$@,$@,$($@_opts))

rocm oneapi openvino:%:	vulkan
	$(call PODMAN_BUILD,$@)
	$(call TOOLBOX_CREATE,$@,$@,$($@_opts))

rocm-nightly:	vulkan
	$(call PODMAN_BUILD,$@,--build-arg=ROCM_PACKAGES=$(ROCM_PACKAGES))
	$(call TOOLBOX_CREATE,$@,$@,$(rocm_opts))

help:
	@printf '$(GREEN)$(BOLD)%s$(CLEAR)|' $(RUNTIMES) | sed -e 's/|$$//'; \
		echo -e '\tBuild toolbox for <given> runtime'
	@echo -e '$(GREEN)$(BOLD)rocm-nightly$(CLEAR)\t\t\tBuild ROCm toolbox from nightly release of TheRock'
	@echo -e '$(GREEN)$(BOLD)help$(CLEAR)\t\t\t\tPrint this help message'
