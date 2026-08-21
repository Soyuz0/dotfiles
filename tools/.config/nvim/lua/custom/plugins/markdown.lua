return {
  {
    'MeanderingProgrammer/render-markdown.nvim',
    dependencies = { 'nvim-treesitter/nvim-treesitter', 'echasnovski/mini.icons' },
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
