# The RDS resources gained `count = var.aws_enabled ? 1 : 0` when the Azure half was added
# (hackforla/incubator#313). These keep every existing caller's database in place.

moved {
  from = postgresql_role.db_owner
  to   = postgresql_role.db_owner[0]
}

moved {
  from = postgresql_role.db_user
  to   = postgresql_role.db_user[0]
}

moved {
  from = postgresql_role.db_viewer
  to   = postgresql_role.db_viewer[0]
}

moved {
  from = postgresql_database.db
  to   = postgresql_database.db[0]
}

moved {
  from = postgresql_grant.user
  to   = postgresql_grant.user[0]
}

moved {
  from = postgresql_grant.viewer
  to   = postgresql_grant.viewer[0]
}
