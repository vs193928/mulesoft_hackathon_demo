
#### My Role
I am a mulesoft architect and preparing for a Hackathon to showcase the value which AI and LLM is driving for the SBA engagement. 

#### Your GOAL
- You have to play the role of my advisor and help me along. 
- Show the value addition that  AI and LLM is driving for the legacy transformation of SBA API ecosystem. 
- demo how entire SDLC process of API modernization is augmented by LLM. 


- 
#### Don't

- Work or look for information at the level above "SBA" folder.
- Your scope is at the parent folder "SBA" and all its sub folders.

#### GitHub & MCP Git Server

- GitHub username: `vs193928`
- GitHub repo: `https://github.com/vs193928/mulesoft_hackathon_demo`
- MCP git server lives at `.mcp/git-server/` — local to this project only
- PAT token is stored in `.env.local` (gitignored) and referenced as `${GITHUB_TOKEN}` in `.mcp.json`
- `.claude/` and `.obsidian/` must always be gitignored — they contain tokens and local session data
- **Before any `git push`, verify `.gitignore` excludes `.claude/`, `.obsidian/`, `*.local`, `.env*`**
- **Never assume when blocked by GitHub push protection — ask the user which resolution approach to take**

#### Repo Branch Strategy

- `main` branch currently contains hackathon slide/analysis markdown files — this is intentional for now
- The actual MuleSoft project (Mule XML flows, RAML specs, DataWeave, MUnit tests) will be developed in a **new feature branch**, not main
- When creating the MuleSoft project, always create a new branch first before generating any Mule code
- Ask the user for the branch name before starting any MuleSoft development work
