resource "aws_db_instance" "rds" {
  allocated_storage      = 20
  identifier = "book-rds"
  db_subnet_group_name   = aws_db_subnet_group.sub-grp.id
  engine                 = "mysql"
  engine_version         = "8.0"
  instance_class         = "db.t3.micro"
  multi_az               = true
  db_name                = "test"
  username               = var.rds-username
  password               = var.rds-password
  skip_final_snapshot    = true
  vpc_security_group_ids = [aws_security_group.book-rds-sg.id]
  depends_on = [ aws_db_subnet_group.sub-grp ]
  publicly_accessible = false
  backup_retention_period = 1

  
  tags = {
    DB_identifier = "book-rds"
  }
}

resource "aws_db_subnet_group" "sub-grp" {
  name       = "main"
  subnet_ids = [aws_subnet.prvt7.id, aws_subnet.prvt8.id]
  depends_on = [ aws_subnet.prvt7,aws_subnet.prvt8 ]

  tags = {
    Name = "My DB subnet group"
  }

}

# -----------------------------------------------------
# 1. Create temporary EC2 instance to run SQL commands
# -----------------------------------------------------
resource "aws_instance" "sql_runner" {
  ami                    = "ami-0c2b8ca1dad447f8a"    # Amazon Linux 2 AMI (update AMI ID per region)
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.pub1.id        # Must be in same VPC/subnet as RDS
  vpc_security_group_ids = [aws_security_group.bastion-host.id]
  key_name               = var.keypair                # Your SSH key name

  tags = {
    Name = "sql-runner"
  }

  # Install MySQL client
  user_data = <<-EOF
    #!/bin/bash
    yum update -y
    sudo dnf install -y mariadb105
  EOF
}

# -----------------------------------------------------
# 2. Upload the SQL file to EC2
# -----------------------------------------------------
resource "local_file" "schema_sql" {
  content = <<-SQL
    SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";

-- Create the database if it doesn't exist
CREATE DATABASE IF NOT EXISTS test;

-- Use the test database
USE test;

-- Table structure for table `books`
CREATE TABLE IF NOT EXISTS `books` (
  `id` int(11) NOT NULL,
  `title` varchar(300) NOT NULL,
  `desc` varchar(500) NOT NULL,
  `price` float NOT NULL,
  `cover` varchar(500) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=latin1 COLLATE=latin1_swedish_ci;

-- Dumping data for table `books`
INSERT INTO `books` (`id`, `title`, `desc`, `price`, `cover`) VALUES
(1, 'MultiCloud', 'this is mutlicloud with devops cource by veera sir nareshit ', 2343.2, 'https://docs.multy.dev/assets/images/multi-cloud-314609adeec670988dff0882a93fdcb0.png'),
(2, 'DevOps', 'if you understand the devops it is very easy', 2342.3, 'https://media.licdn.com/dms/image/v2/D5612AQHsA9dJVtZRdw/article-cover_image-shrink_720_1280/article-cover_image-shrink_720_1280/0/1730826289071?e=2147483647&v=beta&t=JGr0gJH6RE9b1Dk7nHAYF14Kmv96Gm519UOy_rSa3xE');

-- Add primary key for the books table
ALTER TABLE `books`
  ADD PRIMARY KEY (`id`);

-- Set auto increment for the `id` column
ALTER TABLE `books`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

COMMIT;
  SQL

  filename = "${path.module}/schema.sql"
}

# -----------------------------------------------------
# 3. Copy SQL file to EC2 and execute it
# -----------------------------------------------------
resource "null_resource" "execute_sql" {
  depends_on = [
    aws_db_instance.rds,
    aws_instance.sql_runner,
    local_file.schema_sql
  ]

  connection {
    type        = "ssh"
    host        = aws_instance.sql_runner.public_ip
    user        = "ec2-user"
    private_key = file("C:/Users/JOHN/Downloads/sql-key.pem")    # path of your private key
  }

  provisioner "file" {
    source      = "./schema.sql"
    destination = "/tmp/schema.sql"
  }

  provisioner "remote-exec" {
    inline = [
      "sudo yum install -y mysql",
      "mysql -h ${aws_db_instance.rds.address} -u ${var.rds-username} -p${var.rds-password} < /tmp/schema.sql"
    ]
  }
}

