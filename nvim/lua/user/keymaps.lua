local map = vim.keymap.set

map("n", "<leader>e", "<cmd>NvimTreeToggle<cr>", { desc = "Explorador de archivos" })
map("n", "<leader>ff", "<cmd>Telescope find_files<cr>", { desc = "Buscar archivos" })
map("n", "<leader>fg", "<cmd>Telescope live_grep<cr>", { desc = "Buscar texto" })
map("n", "<leader>fb", "<cmd>Telescope buffers<cr>", { desc = "Buffers abiertos" })
map("n", "<leader>fh", "<cmd>Telescope help_tags<cr>", { desc = "Ayuda" })

local bridge = require("user.herdr-bridge")
map("v", "<leader>cs", function() bridge.send_selection() end, { desc = "Agente: enviar selección" })
map("n", "<leader>cl", function() bridge.send_current_line() end, { desc = "Agente: enviar línea" })
map("n", "<leader>cf", function() bridge.send_file() end, { desc = "Agente: enviar archivo" })
