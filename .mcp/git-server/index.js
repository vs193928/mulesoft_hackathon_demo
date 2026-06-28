import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { CallToolRequestSchema, ListToolsRequestSchema } from "@modelcontextprotocol/sdk/types.js";
import { simpleGit } from "simple-git";
import { execSync } from "child_process";

const REPO_PATH = process.env.REPO_PATH || process.cwd();
const GITHUB_TOKEN = process.env.GITHUB_TOKEN;
const GITHUB_USERNAME = process.env.GITHUB_USERNAME;

const git = simpleGit(REPO_PATH);

// ── GitHub REST helper ────────────────────────────────────────────────────────
async function githubApi(method, path, body) {
  const url = `https://api.github.com${path}`;
  const res = await fetch(url, {
    method,
    headers: {
      Authorization: `token ${GITHUB_TOKEN}`,
      Accept: "application/vnd.github+json",
      "Content-Type": "application/json",
      "X-GitHub-Api-Version": "2022-11-28",
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  const data = text ? JSON.parse(text) : {};
  if (!res.ok) throw new Error(`GitHub API ${res.status}: ${data.message || text}`);
  return data;
}

// ── Tool definitions ──────────────────────────────────────────────────────────
const TOOLS = [
  {
    name: "git_status",
    description: "Show working tree status — staged, unstaged, and untracked files.",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "git_log",
    description: "Show recent commit history.",
    inputSchema: {
      type: "object",
      properties: {
        limit: { type: "number", description: "Number of commits to return (default 10)" },
      },
    },
  },
  {
    name: "git_diff",
    description: "Show diff of unstaged or staged changes.",
    inputSchema: {
      type: "object",
      properties: {
        staged: { type: "boolean", description: "Show staged diff (default false)" },
      },
    },
  },
  {
    name: "git_list_branches",
    description: "List all local branches.",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "git_create_branch",
    description: "Create a new local branch, optionally checking it out.",
    inputSchema: {
      type: "object",
      required: ["branch"],
      properties: {
        branch: { type: "string", description: "New branch name" },
        checkout: { type: "boolean", description: "Switch to the new branch (default true)" },
        from: { type: "string", description: "Base branch or commit (default: current HEAD)" },
      },
    },
  },
  {
    name: "git_checkout",
    description: "Switch to an existing branch.",
    inputSchema: {
      type: "object",
      required: ["branch"],
      properties: {
        branch: { type: "string" },
      },
    },
  },
  {
    name: "git_add",
    description: "Stage files for commit.",
    inputSchema: {
      type: "object",
      properties: {
        files: {
          type: "array",
          items: { type: "string" },
          description: "File paths to stage. Omit or pass ['.'] to stage all changes.",
        },
      },
    },
  },
  {
    name: "git_commit",
    description: "Commit staged changes.",
    inputSchema: {
      type: "object",
      required: ["message"],
      properties: {
        message: { type: "string", description: "Commit message" },
      },
    },
  },
  {
    name: "git_push",
    description: "Push current branch to remote origin.",
    inputSchema: {
      type: "object",
      properties: {
        set_upstream: { type: "boolean", description: "Set upstream tracking (default true for new branches)" },
      },
    },
  },
  {
    name: "git_pull",
    description: "Pull latest changes from remote origin.",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "git_stash",
    description: "Stash or pop uncommitted changes.",
    inputSchema: {
      type: "object",
      properties: {
        action: { type: "string", enum: ["push", "pop", "list"], description: "default: push" },
        message: { type: "string", description: "Stash message (for push)" },
      },
    },
  },
  {
    name: "github_create_repo",
    description: "Create a new GitHub repository under the authenticated user.",
    inputSchema: {
      type: "object",
      required: ["name"],
      properties: {
        name: { type: "string", description: "Repository name" },
        description: { type: "string" },
        private: { type: "boolean", description: "Make repo private (default false)" },
        auto_init: { type: "boolean", description: "Initialise with README (default false)" },
      },
    },
  },
  {
    name: "github_list_branches",
    description: "List all branches in a GitHub repository.",
    inputSchema: {
      type: "object",
      required: ["repo"],
      properties: {
        repo: { type: "string", description: "Repository name (owner inferred from GITHUB_USERNAME)" },
      },
    },
  },
  {
    name: "github_create_branch",
    description: "Create a branch on GitHub from a given SHA or branch name.",
    inputSchema: {
      type: "object",
      required: ["repo", "branch", "from"],
      properties: {
        repo: { type: "string" },
        branch: { type: "string", description: "New branch name" },
        from: { type: "string", description: "Source branch name or SHA" },
      },
    },
  },
  {
    name: "github_create_pr",
    description: "Open a pull request on GitHub.",
    inputSchema: {
      type: "object",
      required: ["repo", "title", "head", "base"],
      properties: {
        repo: { type: "string" },
        title: { type: "string" },
        body: { type: "string" },
        head: { type: "string", description: "Source branch" },
        base: { type: "string", description: "Target branch (e.g. main)" },
        draft: { type: "boolean", description: "Open as draft PR" },
      },
    },
  },
  {
    name: "github_list_prs",
    description: "List open pull requests in a GitHub repository.",
    inputSchema: {
      type: "object",
      required: ["repo"],
      properties: {
        repo: { type: "string" },
        state: { type: "string", enum: ["open", "closed", "all"], description: "default: open" },
      },
    },
  },
  {
    name: "github_get_repo",
    description: "Get metadata for a GitHub repository.",
    inputSchema: {
      type: "object",
      required: ["repo"],
      properties: {
        repo: { type: "string" },
      },
    },
  },
  {
    name: "github_add_remote_and_push",
    description: "Add GitHub remote to local repo and push all branches.",
    inputSchema: {
      type: "object",
      required: ["repo"],
      properties: {
        repo: { type: "string", description: "GitHub repo name (must already exist)" },
        branch: { type: "string", description: "Branch to push (default: current branch)" },
      },
    },
  },
];

// ── Tool handlers ─────────────────────────────────────────────────────────────
async function handleTool(name, args) {
  switch (name) {

    case "git_status": {
      const status = await git.status();
      return JSON.stringify(status, null, 2);
    }

    case "git_log": {
      const log = await git.log({ maxCount: args.limit || 10 });
      return log.all.map(c => `${c.hash.slice(0,7)} ${c.date.slice(0,10)} ${c.author_name}: ${c.message}`).join("\n");
    }

    case "git_diff": {
      const diff = args.staged ? await git.diff(["--staged"]) : await git.diff();
      return diff || "(no changes)";
    }

    case "git_list_branches": {
      const branches = await git.branchLocal();
      return branches.all.map(b => b === branches.current ? `* ${b}` : `  ${b}`).join("\n");
    }

    case "git_create_branch": {
      if (args.from) await git.checkoutBranch(args.branch, args.from);
      else await git.checkoutLocalBranch(args.branch);
      if (args.checkout === false) await git.checkout("-");
      return `Branch '${args.branch}' created${args.checkout !== false ? " and checked out" : ""}.`;
    }

    case "git_checkout": {
      await git.checkout(args.branch);
      return `Switched to branch '${args.branch}'.`;
    }

    case "git_add": {
      const files = (args.files && args.files.length) ? args.files : ["."];
      await git.add(files);
      return `Staged: ${files.join(", ")}`;
    }

    case "git_commit": {
      const result = await git.commit(args.message);
      return `Committed: ${result.commit} — ${args.message}`;
    }

    case "git_push": {
      const branch = (await git.status()).current;
      const remotes = await git.getRemotes();
      if (!remotes.length) return "No remote configured. Use github_add_remote_and_push first.";
      const options = args.set_upstream !== false ? ["--set-upstream", "origin", branch] : [];
      await git.push("origin", branch, options);
      return `Pushed branch '${branch}' to origin.`;
    }

    case "git_pull": {
      const result = await git.pull();
      return `Pulled. ${result.summary.changes} change(s), ${result.summary.insertions} insertion(s), ${result.summary.deletions} deletion(s).`;
    }

    case "git_stash": {
      const action = args.action || "push";
      if (action === "push") {
        await git.stash(args.message ? ["push", "-m", args.message] : ["push"]);
        return "Changes stashed.";
      } else if (action === "pop") {
        await git.stash(["pop"]);
        return "Stash popped.";
      } else {
        const list = await git.stash(["list"]);
        return list || "(no stashes)";
      }
    }

    case "github_create_repo": {
      const data = await githubApi("POST", "/user/repos", {
        name: args.name,
        description: args.description || "",
        private: args.private || false,
        auto_init: args.auto_init || false,
      });
      return `Repo created: ${data.html_url}`;
    }

    case "github_list_branches": {
      const data = await githubApi("GET", `/repos/${GITHUB_USERNAME}/${args.repo}/branches`);
      return data.map(b => b.name).join("\n");
    }

    case "github_create_branch": {
      // resolve SHA from source branch if not already a SHA
      let sha = args.from;
      if (!/^[0-9a-f]{40}$/i.test(sha)) {
        const ref = await githubApi("GET", `/repos/${GITHUB_USERNAME}/${args.repo}/git/ref/heads/${args.from}`);
        sha = ref.object.sha;
      }
      const data = await githubApi("POST", `/repos/${GITHUB_USERNAME}/${args.repo}/git/refs`, {
        ref: `refs/heads/${args.branch}`,
        sha,
      });
      return `Branch '${args.branch}' created on GitHub from SHA ${sha.slice(0,7)}.`;
    }

    case "github_create_pr": {
      const data = await githubApi("POST", `/repos/${GITHUB_USERNAME}/${args.repo}/pulls`, {
        title: args.title,
        body: args.body || "",
        head: args.head,
        base: args.base,
        draft: args.draft || false,
      });
      return `PR #${data.number} created: ${data.html_url}`;
    }

    case "github_list_prs": {
      const state = args.state || "open";
      const data = await githubApi("GET", `/repos/${GITHUB_USERNAME}/${args.repo}/pulls?state=${state}`);
      if (!data.length) return `No ${state} pull requests.`;
      return data.map(p => `#${p.number} [${p.state}] ${p.title} (${p.head.ref} → ${p.base.ref})`).join("\n");
    }

    case "github_get_repo": {
      const data = await githubApi("GET", `/repos/${GITHUB_USERNAME}/${args.repo}`);
      return JSON.stringify({ name: data.full_name, description: data.description, default_branch: data.default_branch, private: data.private, url: data.html_url, stars: data.stargazers_count, open_issues: data.open_issues_count }, null, 2);
    }

    case "github_add_remote_and_push": {
      const remotes = await git.getRemotes();
      const repoUrl = `https://${GITHUB_TOKEN}@github.com/${GITHUB_USERNAME}/${args.repo}.git`;
      if (!remotes.find(r => r.name === "origin")) {
        await git.addRemote("origin", repoUrl);
      } else {
        await git.remote(["set-url", "origin", repoUrl]);
      }
      const branch = args.branch || (await git.status()).current;
      await git.push("origin", branch, ["--set-upstream"]);
      return `Remote set and branch '${branch}' pushed to https://github.com/${GITHUB_USERNAME}/${args.repo}`;
    }

    default:
      throw new Error(`Unknown tool: ${name}`);
  }
}

// ── Server bootstrap ──────────────────────────────────────────────────────────
const server = new Server(
  { name: "git-mcp-server", version: "1.0.0" },
  { capabilities: { tools: {} } }
);

server.setRequestHandler(ListToolsRequestSchema, async () => ({ tools: TOOLS }));

server.setRequestHandler(CallToolRequestSchema, async (request) => {
  const { name, arguments: args } = request.params;
  try {
    const result = await handleTool(name, args || {});
    return { content: [{ type: "text", text: result }] };
  } catch (err) {
    return { content: [{ type: "text", text: `Error: ${err.message}` }], isError: true };
  }
});

const transport = new StdioServerTransport();
await server.connect(transport);
