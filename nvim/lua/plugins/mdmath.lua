return {
    'Thiago4532/mdmath.nvim',
    dependencies = {
        'nvim-treesitter/nvim-treesitter',
    },
    build = 'npm ci --prefix mdmath-js --ignore-scripts --no-audit --no-fund',
    -- Keep prompt source visible. MdMath overlays use local PNG paths that
    -- an SSH client's terminal cannot read.
    opts = {
        filetypes = (vim.env.PI_PROMPT_EDITOR == '1' or vim.env.SSH_CONNECTION) and {} or { 'markdown' },
    },
}
