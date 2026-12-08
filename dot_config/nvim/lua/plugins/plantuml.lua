return {
	"charlesnicholson/plantuml.nvim",
	opts = {
		use_docker = true,
		docker_image = "plantuml/plantuml-server:jetty",
		docker_port = 8080,
		docker_remove_on_stop = true,
	},
	config = function(_, opts)
		if vim.fn.has("wsl") == 1 then
			-- Windows executables aren't on PATH with appendWindowsPath=false.
			require("plantuml.browser").open = function(url)
				local job = vim.fn.jobstart({
					"/mnt/c/Windows/System32/cmd.exe",
					"/c",
					"start",
					'""',
					url,
				}, {
					cwd = "/mnt/c",
					on_exit = function(_, code)
						if code ~= 0 then
							vim.notify(
								"[plantuml.nvim] Browser launcher exited with code " .. code,
								vim.log.levels.ERROR
							)
						end
					end,
				})
				if job <= 0 then
					vim.notify("[plantuml.nvim] Failed to start Windows browser launcher", vim.log.levels.ERROR)
				end
			end
		end
		require("plantuml").setup(opts)
	end,
}
