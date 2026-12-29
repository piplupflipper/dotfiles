# よく使う操作の入口。引数なしの `make` で一覧を表示する。
# macOS 標準の GNU Make 3.81 でも動く書き方に留める。

DOTFILES := bash scripts/dotfiles.sh

# userhome/.local/bin には bash 以外のスクリプトも置くので、shebang が bash のものだけ対象にする
SHELL_FILES = scripts/*.sh scripts/lib/*.sh tests/scripts/*.sh \
	userhome/.bashrc.common userhome/.bashrc.exec-fish \
	$$(grep -l '^\#!.*bash' userhome/.local/bin/*)
TOML_FILES = userhome/.config/mise/config.toml userhome/.config/mise/conf.d/*.toml \
	userhome/.config/herdr/config.toml
# 構文を見るだけなので、luajit が無ければ nvim に内蔵のもので代用する
LUA = $$(command -v luajit || echo 'nvim -l')

.DEFAULT_GOAL := help

.PHONY: help
help: ## この一覧を表示する
	@awk -F ':.*## ' '/^## /{printf "\n%s\n", substr($$0, 4)} /^[a-z-]+:.*## /{printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

## 導入と配置

.PHONY: setup
setup: ## OS パッケージの確認、配置、ツールの導入 (sudo なし)
	$(DOTFILES) setup

.PHONY: setup-system
setup-system: ## setup に加えて、不足する OS パッケージも入れる (Linux は sudo が要る)
	$(DOTFILES) setup --system-deps

.PHONY: link
link: ## $HOME へ配置する。ファイルを足したときに実行する
	$(DOTFILES) link

.PHONY: link-dry-run
link-dry-run: ## link で何が変わるかだけを表示する
	$(DOTFILES) link --dry-run

.PHONY: unlink
unlink: ## link が配置したものを外す
	$(DOTFILES) unlink

.PHONY: unlink-dry-run
unlink-dry-run: ## unlink で何が外れるかだけを表示する
	$(DOTFILES) unlink --dry-run

.PHONY: pull
pull: ## 最新を取り込んで配置し直す (未コミットの変更は残る)
	git pull --rebase --autostash
	$(DOTFILES) link

## 状態の確認

.PHONY: status
status: ## 配置と OS パッケージとツールの不足を表示する
	mise dot status
	mise bootstrap packages status
	mise ls --missing

.PHONY: outdated
outdated: ## 新しい版があるツールを表示する
	env -u GITLAB_TOKEN mise outdated --bump

## ツール

# GITLAB_TOKEN に self-hosted GitLab の PAT が入っていると、glab の取得が 401 で失敗する
.PHONY: tools
tools: ## config.toml のツールを入れる
	env -u GITLAB_TOKEN mise install

## 検査 (CI も同じターゲットを使う)

.PHONY: check
check: lint test ## lint と test をまとめて実行する (make -j check で並列)

.PHONY: lint
lint: lint-shell lint-toml lint-fish lint-lua ## 静的チェックをすべて実行する

.PHONY: lint-shell
lint-shell: ## shellcheck
	shellcheck --severity=warning $(SHELL_FILES)

.PHONY: lint-toml
lint-toml: ## TOML の構文と整形
	taplo lint $(TOML_FILES)
	taplo fmt --check $(TOML_FILES)

.PHONY: lint-fish
lint-fish: ## fish の構文
	find userhome -name '*.fish' -print0 | xargs -0 -n1 fish --no-execute

.PHONY: lint-lua
lint-lua: ## nvim の Lua の構文
	find userhome/.config/nvim -name '*.lua' -print0 | xargs -0 $(LUA) tests/lint/lua-syntax.lua

.PHONY: test
test: ## scripts/ のテスト (一時 HOME で動く)
	bash tests/scripts/run.sh
