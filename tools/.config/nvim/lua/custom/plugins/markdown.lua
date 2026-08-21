return {
  {
    'stevearc/dressing.nvim',
    opts = {
      input = {
        get_config = function(opts)
          if opts.kind == 'lesson_question' then
            return {
              relative = 'cursor',
              override = function(config)
                config.anchor = 'NW'
                config.row = 1
                config.col = 0
                return config
              end,
            }
          end
        end,
      },
    },
  },
  {
    'MeanderingProgrammer/render-markdown.nvim',
    dependencies = { 'nvim-treesitter/nvim-treesitter', 'echasnovski/mini.icons' },
    init = function()
      vim.api.nvim_create_autocmd('FileType', {
        pattern = 'markdown',
        callback = function(event)
          vim.keymap.set('n', '<leader>mq', function()
            local lines = vim.api.nvim_buf_get_lines(event.buf, 0, -1, false)
            local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
            if not lines[cursor_line]:match '^%s*$' then
              vim.notify('Place the cursor on a blank line below the paragraph', vim.log.levels.WARN)
              return
            end

            local previous_line = cursor_line - 1
            while previous_line > 0 and lines[previous_line]:match '^%s*$' do
              previous_line = previous_line - 1
            end
            if previous_line == 0 then
              vim.notify('No paragraph above the cursor', vim.log.levels.WARN)
              return
            end

            vim.ui.input({ prompt = 'Question: ', kind = 'lesson_question' }, function(question)
              if not question or question == '' then
                return
              end

              local next_id = 1
              for _, line in ipairs(lines) do
                local id = tonumber(line:match '%[!question%]%s+Q%-(%d+)')
                if id and id >= next_id then
                  next_id = id + 1
                end
              end

              vim.api.nvim_buf_set_lines(event.buf, cursor_line, cursor_line, false, {
                string.format('> [!question] Q-%03d', next_id),
                '> ' .. question,
                '',
              })
              vim.cmd 'silent write'
              vim.notify(string.format('Added question Q-%03d', next_id))
            end)
          end, { buffer = event.buf, desc = 'Add lesson question' })
        end,
      })
    end,
    opts = {
      latex = {
        enabled = true,
        converter = { vim.fn.expand '~/.local/bin/latex2text' },
        inline = true,
        block = false,
      },
    },
  },
  {
    'sunbluesome/mathpng.nvim',
    commit = 'd422e51ecc813249361cdf3d99b7fcd67a03841c',
    dependencies = { '3rd/image.nvim' },
    ft = { 'markdown' },
    keys = {
      {
        '<leader>pm',
        function()
          require('custom.math-images').toggle()
        end,
        desc = 'Toggle display math images',
      },
    },
    config = function()
      require('custom.math-images').setup()
    end,
  },
  {
    '3rd/image.nvim',
    build = false,
    opts = {
      backend = 'kitty',
      processor = 'magick_cli',
      integrations = {
        markdown = {
          enabled = true,
          clear_in_insert_mode = false,
          download_remote_images = true,
          only_render_image_at_cursor = false,
        },
      },
      max_height_window_percentage = 50,
      tmux_show_only_in_active_window = true,
      hijack_file_patterns = { '*.png', '*.jpg', '*.jpeg', '*.gif', '*.webp', '*.svg' },
    },
  },
  {
    '3rd/diagram.nvim',
    dependencies = { '3rd/image.nvim' },
    opts = function()
      return {
        integrations = {
          require 'diagram.integrations.markdown',
        },
        renderer_options = {
          mermaid = {
            theme = 'dark',
            scale = 2,
          },
        },
      }
    end,
  },
}
