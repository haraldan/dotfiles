return {
	"rshkarin/mason-nvim-lint",
	dependencies = { "mason-org/mason.nvim", "mfussenegger/nvim-lint", "charlesnicholson/plantuml.nvim" },
	config = function()
		local lint = require("lint")
		lint.linters_by_ft = {
			plantuml = { "plantuml" },
		}
		lint.linters.plantuml = {
			cmd = "curl",
			stdin = true,
			stream = "both",
			ignore_exitcode = true,
			args = {
				"--disable",
				"--silent",
				"--show-error",
				"--noproxy",
				"*",
				"--max-time",
				"15",
				"--retry",
				"15",
				"--retry-connrefused",
				"--retry-delay",
				"1",
				"--retry-max-time",
				"15",
				"--dump-header",
				"-",
				"--output",
				"/dev/null",
				"--header",
				"Content-Type: text/plain; charset=utf-8",
				"--data-binary",
				"@-",
				function()
					local config = require("plantuml").get_config()
					assert(config.use_docker, "PlantUML lint requires the local Docker server")
					return "http://127.0.0.1:" .. config.docker_port .. "/svg"
				end,
			},
			parser = function(output)
				local headers = {}
				local status
				for line in vim.gsplit(output, "\n", { plain = true }) do
					status = line:match("^HTTP/%S+%s+(%d+)") or status
					local name, value = line:match("^([^:%s]+):%s*(.-)%s*$")
					if name then
						headers[name:lower()] = value
					end
				end

				local message = headers["x-plantuml-diagram-error"]
				if not message and status == "200" and (headers["content-type"] or ""):match("^image/svg%+xml") then
					return {}
				end
				if not status and output:find("curl: %(7%)") then
					message =
						"Cannot reach local PlantUML server. Run :PlantumlServerStart, wait for Docker, then save again."
				end
				local line = headers["x-plantuml-diagram-error-line"] or ""
				return {
					{
						-- PlantUML's HTTP error-line header is already zero-based.
						lnum = tonumber(line:match("%d+")) or 0,
						col = 0,
						severity = vim.diagnostic.severity.ERROR,
						source = "plantuml",
						message = message
							or (
								"PlantUML server check failed: " .. (status and ("HTTP " .. status) or vim.trim(output))
							),
					},
				}
			end,
		}
		require("mason-nvim-lint").setup({
			ensure_installed = { "shellcheck" },
			ignore_install = { "plantuml" },
		})
		vim.api.nvim_create_autocmd("BufWritePost", {
			group = vim.api.nvim_create_augroup("plantuml-lint", { clear = true }),
			callback = function(event)
				if vim.bo[event.buf].filetype == "plantuml" then
					lint.try_lint()
				end
			end,
		})
	end,
}
