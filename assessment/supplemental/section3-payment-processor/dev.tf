module "payment_processor" {
  source = "../modules/service-stack"

  service_name    = "payment-processor"
  vpc_id          = data.terraform_remote_state.network.outputs.vpc_id
  db_subnet_group = data.terraform_remote_state.network.outputs.db_subnet_group
  cluster_name    = data.terraform_remote_state.network.outputs.cluster_name
  namespace       = "services"

  db_instance_class       = "db.t3.small"
  db_storage_gb           = 50
  db_max_storage_gb       = 100
  db_multi_az             = false
  db_backup_days          = 7
  db_skip_final_snapshot  = true
  db_encryption           = true
  db_performance_insights = false

  cache_node_type     = "cache.t3.micro"
  cache_cluster_mode  = false
  cache_snapshot_days = 0

  app_replicas       = 2
  app_cpu_request    = "250m"
  app_memory_request = "512Mi"
  app_cpu_limit      = "500m"
  app_memory_limit   = "1Gi"

  enable_workers        = true
  worker_replicas       = 1
  worker_cpu_request    = "250m"
  worker_memory_request = "512Mi"
  worker_cpu_limit      = "500m"
  worker_memory_limit   = "1Gi"
}

