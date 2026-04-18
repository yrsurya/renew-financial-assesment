module "payment_processor" {
  source = "../modules/service-stack"

  service_name    = "payment-processor"
  vpc_id          = data.terraform_remote_state.network.outputs.vpc_id
  db_subnet_group = data.terraform_remote_state.network.outputs.db_subnet_group
  cluster_name    = data.terraform_remote_state.network.outputs.cluster_name
  namespace       = "services"

  db_instance_class       = "db.r6g.large"
  db_storage_gb           = 200
  db_max_storage_gb       = 1000
  db_multi_az             = true
  db_backup_days          = 35
  db_skip_final_snapshot  = false
  db_encryption           = true
  db_performance_insights = true

  cache_node_type     = "cache.r6g.large"
  cache_cluster_mode  = true
  cache_snapshot_days = 7

  app_replicas       = 4
  app_cpu_request    = "500m"
  app_memory_request = "1Gi"
  app_cpu_limit      = "1"
  app_memory_limit   = "2Gi"

  enable_workers        = true
  worker_replicas       = 4
  worker_cpu_request    = "500m"
  worker_memory_request = "1Gi"
  worker_cpu_limit      = "1"
  worker_memory_limit   = "2Gi"
}
