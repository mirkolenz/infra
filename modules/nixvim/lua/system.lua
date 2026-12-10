-- `vim.system` for `vim.async` tasks. It resumes the task on the main loop,
-- where the API is usable. The process object is closable itself,
-- so closing the task stops the process.
return function(cmd, opts)
  return vim.async.await(function(done)
    return vim.system(cmd, opts, vim.schedule_wrap(done))
  end)
end
