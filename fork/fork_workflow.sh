#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

git_repo() {
  git -C "$REPO_ROOT" "$@"
}

fail() {
  printf '错误：%s\n' "$*" >&2
  exit 1
}

normalize_github_repo() {
  local remote_url="$1"
  local path

  case "$remote_url" in
    https://github.com/*)
      path="${remote_url#https://github.com/}"
      ;;
    ssh://git@github.com/*)
      path="${remote_url#ssh://git@github.com/}"
      ;;
    git@github.com:*)
      path="${remote_url#git@github.com:}"
      ;;
    *)
      return 1
      ;;
  esac

  path="${path%.git}"
  printf '%s' "$path" | tr '[:upper:]' '[:lower:]'
}

require_remote() {
  local name="$1"
  local expected="$2"
  local fetch_url
  local normalized

  fetch_url="$(git_repo remote get-url "$name" 2>/dev/null)" ||
    fail "缺少远程仓库 $name。请先按 fork/GITHUB_FORK_WORKFLOW.md 配置。"
  normalized="$(normalize_github_repo "$fetch_url")" ||
    fail "$name 的地址不是受支持的 GitHub URL：$fetch_url"

  if [[ "$normalized" != "$expected" ]]; then
    fail "$name 指向 $fetch_url，预期仓库是 $expected。为避免推错目标，脚本已停止。"
  fi
}

require_remotes() {
  require_remote origin "yangyboom/pure_live_ohos"
  require_remote upstream "docomola/pure_live_ohos"

  local push_url
  local normalized_push
  push_url="$(git_repo remote get-url --push origin 2>/dev/null)" ||
    fail "无法读取 origin 的推送地址。"
  normalized_push="$(normalize_github_repo "$push_url")" ||
    fail "origin 推送地址不是受支持的 GitHub URL：$push_url"
  [[ "$normalized_push" == "yangyboom/pure_live_ohos" ]] ||
    fail "origin 的推送地址不是你的 fork：$push_url"
}

current_branch() {
  git_repo symbolic-ref --quiet --short HEAD ||
    fail "当前处于 detached HEAD，不能安全推送分支。"
}

show_divergence() {
  local local_ref="$1"
  local remote_ref="$2"
  local label="$3"
  local local_only
  local remote_only

  if ! git_repo show-ref --verify --quiet "refs/remotes/$remote_ref"; then
    printf '%s：远程分支尚不存在。\n' "$label"
    return
  fi

  read -r local_only remote_only < <(
    git_repo rev-list --left-right --count "${local_ref}...${remote_ref}"
  )
  printf '%s：本地独有 %s 个提交，远程独有 %s 个提交。\n' \
    "$label" "$local_only" "$remote_only"
}

fetch_and_report() {
  require_remotes

  printf '\n正在获取你的 fork（origin）和原项目（upstream）……\n'
  git_repo fetch origin
  git_repo fetch upstream

  local branch
  local incoming
  branch="$(current_branch)"
  printf '\n当前分支：%s\n' "$branch"

  show_divergence "HEAD" "origin/$branch" "与你的 fork/$branch 比较"
  show_divergence "HEAD" "upstream/master" "与原项目 upstream/master 比较"

  if git_repo show-ref --verify --quiet refs/remotes/upstream/master; then
    incoming="$(git_repo rev-list --count "HEAD..upstream/master")"
    if [[ "$incoming" -gt 0 ]]; then
      printf '\n原项目有 %s 个当前分支尚未包含的提交：\n' "$incoming"
      git_repo log --oneline --decorate "HEAD..upstream/master"
      printf '\n仓库策略要求先完成逐提交、逐文件审查；本脚本不会自动合并。\n'
    else
      printf '\n当前分支已包含 upstream/master 的提交。\n'
    fi
  fi

  local status
  status="$(git_repo status --porcelain)"
  if [[ -n "$status" ]]; then
    local changed_count
    changed_count="$(printf '%s\n' "$status" | awk 'END { print NR }')"
    printf '\n工作区有 %s 个未提交路径。fetch 不会改动这些文件。\n' "$changed_count"
  else
    printf '\n工作区干净。\n'
  fi
}

push_current_branch() {
  require_remotes

  local branch
  local remote_only=0
  local local_only=0
  branch="$(current_branch)"

  printf '\n正在刷新你的 fork 分支信息……\n'
  git_repo fetch origin

  if git_repo show-ref --verify --quiet "refs/remotes/origin/$branch"; then
    read -r remote_only local_only < <(
      git_repo rev-list --left-right --count "origin/$branch...HEAD"
    )
    if [[ "$remote_only" -gt 0 && "$local_only" -gt 0 ]]; then
      fail "本地与 origin/$branch 已分叉。先检查并整合远程提交，再推送；脚本不会强制推送。"
    fi
    if [[ "$local_only" -eq 0 ]]; then
      printf '没有尚未推送到 origin/%s 的本地提交。\n' "$branch"
      return
    fi

    printf '准备推送到你的 fork 的提交：\n'
    git_repo log --oneline "origin/$branch..HEAD"
  else
    printf 'origin/%s 尚不存在，将在你的 fork 上创建该分支。\n' "$branch"
    git_repo log --oneline --decorate -5 HEAD
  fi

  if [[ -n "$(git_repo status --porcelain)" ]]; then
    printf '\n提示：未提交的修改不会被推送，也不会被脚本暂存或提交。\n'
  fi

  local answer
  read -r -p "确认推送当前分支 $branch 到你的 fork？输入 yes 继续：" answer
  [[ "$answer" == "yes" ]] || {
    printf '已取消推送。\n'
    return
  }

  git_repo push --set-upstream origin "$branch"
  printf '已推送到 origin/%s。\n' "$branch"
}

print_help() {
  cat <<'EOF'
用法：
  bash fork/fork_workflow.sh          打开交互菜单
  bash fork/fork_workflow.sh fetch    获取两端并查看提交差异
  bash fork/fork_workflow.sh push     将当前分支的已提交内容推送到自己的 fork

fetch 不会合并或改动工作区；push 不会强制推送，也不会提交未提交的修改。
EOF
}

menu() {
  while true; do
    printf '\nPure Live Fork 工作流\n'
    printf '1) 获取并检查 fork / 原项目更新\n'
    printf '2) 推送当前分支到自己的 fork\n'
    printf 'q) 退出\n'
    read -r -p "请选择：" choice || return 0

    case "$choice" in
      1) fetch_and_report ;;
      2) push_current_branch ;;
      q|Q) return 0 ;;
      *) printf '无效选项，请输入 1、2 或 q。\n' ;;
    esac
  done
}

case "${1:-menu}" in
  menu) menu ;;
  fetch) fetch_and_report ;;
  push) push_current_branch ;;
  -h|--help|help) print_help ;;
  *) print_help; exit 2 ;;
esac
