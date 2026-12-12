config {
  # Lint local modules through their callers too
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
