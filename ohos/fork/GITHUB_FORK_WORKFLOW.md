# Pure Live Fork 工作流

本地仓库：/Users/2y/Desktop/TV/pure_live/pure_live_ohos

## 远程仓库分工

| 名称 | 地址 | 用途 |
| --- | --- | --- |
| origin | https://github.com/YANGYBoom/pure_live_ohos.git | 你的 fork；本地提交推送到这里 |
| upstream | https://github.com/docomola/pure_live_ohos.git | 原项目；从这里获取上游更新 |

本仓库的 master 跟踪 origin/master，推送默认目标也是 origin。不要把修改推送到 upstream。

## 一键菜单

在项目根目录运行：

    bash fork/fork_workflow.sh

菜单提供：

1. 获取 origin 和 upstream 最新提交，并显示本地分支与两端的提交差异。
2. 将当前分支已经提交的提交推送到你的 fork。执行前会显示待推送提交并要求输入 yes 确认。
q. 退出。

也可以直接运行：

    bash fork/fork_workflow.sh fetch
    bash fork/fork_workflow.sh push

脚本只接受配置为指定 fork 和原项目的 GitHub 地址。获取提交不会改工作区；推送使用普通 fast-forward 规则，不会强制覆盖远程分支。未提交改动不会被推送、暂存或提交。远程与本地已分叉时脚本会停止，要求先检查差异。

## 日常开发与推送

先选择需要提交的文件，再提交并推送：

    git status
    git add <要提交的文件>
    git commit -m "描述本次修改"
    bash fork/fork_workflow.sh push

脚本会把当前分支推到 origin，也就是你的 GitHub fork。未提交的内容继续留在本地工作区。

## 获取原项目更新

先获取并检查，不要直接覆盖本地修改：

    bash fork/fork_workflow.sh fetch

如果发现 upstream/master 有新提交，仓库的 UPSTREAM_REVIEW_POLICY.md 要求先冻结上游 SHA，并逐提交、逐文件审查；因此菜单不会自动把上游代码合并到工作分支。完整审查需要 PowerShell 7（命令 pwsh）：

    UPSTREAM_SHA="$(git rev-parse upstream/master)"
    pwsh -NoProfile -File tool/review_upstream_update.ps1 \
      -BaseRef HEAD \
      -UpstreamRef "$UPSTREAM_SHA" \
      -ReportOnly \
      -OutputPath "local-artifacts/upstream-reviews/upstream-${UPSTREAM_SHA:0:12}.json"

根据审查结果建立 docs/UPSTREAM_AUDIT_<SHA>.md，再运行带审查文档的强制门禁：

    pwsh -NoProfile -File tool/review_upstream_update.ps1 \
      -BaseRef HEAD \
      -UpstreamRef "$UPSTREAM_SHA" \
      -AuditDocument "docs/UPSTREAM_AUDIT_${UPSTREAM_SHA}.md" \
      -ApproveHighRisk

门禁通过后，确认工作区干净，再合并上游并复核仓库：

    git merge upstream/master
    python3 tool/audit_repository.py
    git diff --check

按上游审查文档中的回归计划运行受影响检查。确认本地结果无误后，把合并后的分支推送到自己的 fork：

    git push origin "$(git branch --show-current)"

如果工作区仍有未提交的修改，先提交或暂存并确认状态，再做上游合并。不要用 git reset --hard、git clean 或强制推送来处理分叉。

## 当前配置核对

    git remote -v
    git branch -vv
    git config --local --get remote.pushDefault
    git config --local --get push.default

预期 origin 是 YANGYBoom/pure_live_ohos，upstream 是 docomola/pure_live_ohos，remote.pushDefault 为 origin。
